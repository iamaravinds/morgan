import Foundation

struct NewsItem: Codable, Identifiable, Hashable {
    var id: String
    var title: String
    var url: String
    var source: String
    var score: Int = 0
    var fetchedAt: Date = Date()
    var published: Date? = nil

    /// "2h", "3d", "just now"
    var age: String {
        let ref = published ?? fetchedAt
        let m = Int(Date().timeIntervalSince(ref) / 60)
        if m < 2 { return "just now" }
        if m < 60 { return "\(m)m" }
        if m < 60 * 36 { return "\(m / 60)h" }
        return "\(m / (60 * 24))d"
    }
}

enum DateParse {
    static let iso: ISO8601DateFormatter = { let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f }()
    static let isoPlain: ISO8601DateFormatter = { let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime]; return f }()
    static let rfc822: [DateFormatter] = ["EEE, dd MMM yyyy HH:mm:ss Z", "EEE, dd MMM yyyy HH:mm:ss zzz", "dd MMM yyyy HH:mm:ss Z", "EEE, dd MMM yyyy HH:mm Z"].map {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = $0; return f
    }
    static func parse(_ s: String?) -> Date? {
        guard let s = s?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
        if let d = iso.date(from: s) ?? isoPlain.date(from: s) { return d }
        for f in rfc822 { if let d = f.date(from: s) { return d } }
        return nil
    }
}

/// Pulls headlines from free, keyless sources: Hacker News (Algolia API), Reddit (public JSON), and RSS/Atom feeds.
enum NewsFetcher {
    static let userAgent = "macos:com.aravind.morgan:v0.2 (desktop pet; personal use)"

    static func fetchAll(hn: Bool, reddit: Bool, subreddits: String, rss: [String]) async -> (items: [NewsItem], errors: [String]) {
        var items: [NewsItem] = []
        var errors: [String] = []
        await withTaskGroup(of: Result<[NewsItem], Error>.self) { group in
            if hn { group.addTask { await Result { try await fetchHN() } } }
            if reddit, !subreddits.trimmingCharacters(in: .whitespaces).isEmpty {
                group.addTask { await Result { try await fetchReddit(subreddits) } }
            }
            for feed in rss where !feed.isEmpty { group.addTask { await Result { try await fetchRSS(feed) } } }
            for await r in group {
                switch r {
                case .success(let list): items += list
                case .failure(let e): errors.append(e.localizedDescription)
                }
            }
        }
        // de-dupe by normalised title
        var seen = Set<String>()
        items = items.filter { item in
            let key = item.title.lowercased().replacingOccurrences(of: "[^a-z0-9]", with: "", options: .regularExpression)
            guard key.count > 8, !seen.contains(key) else { return false }
            seen.insert(key)
            return true
        }
        return (items, errors)
    }

    private static func get(_ urlString: String) async throws -> Data {
        guard let url = URL(string: urlString) else { throw URLError(.badURL) }
        var req = URLRequest(url: url)
        req.timeoutInterval = 15
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("application/json, application/rss+xml, application/atom+xml, application/xml, text/xml;q=0.9, */*;q=0.8", forHTTPHeaderField: "Accept")
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            throw NSError(domain: "News", code: code, userInfo: [NSLocalizedDescriptionKey: "\(url.host ?? urlString): HTTP \(code)"])
        }
        return data
    }

    static func fetchHN() async throws -> [NewsItem] {
        let data = try await get("https://hn.algolia.com/api/v1/search?tags=front_page&hitsPerPage=30")
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let hits = obj["hits"] as? [[String: Any]] else { return [] }
        return hits.compactMap { h in
            guard let title = h["title"] as? String, let id = h["objectID"] as? String else { return nil }
            let url = (h["url"] as? String) ?? "https://news.ycombinator.com/item?id=\(id)"
            return NewsItem(id: "hn:\(id)", title: title, url: url, source: "Hacker News", score: (h["points"] as? Int) ?? 0, published: DateParse.parse(h["created_at"] as? String))
        }
    }

    /// Reddit's JSON endpoints reject non-browser clients (403); the Atom feed works with a descriptive User-Agent.
    static func fetchReddit(_ subreddits: String) async throws -> [NewsItem] {
        let subs = subreddits.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: ",", with: "+")
        let data = try await get("https://www.reddit.com/r/\(subs)/hot/.rss?limit=40")
        let parser = FeedParser()
        return parser.parse(data).prefix(40).map { e in
            let sub = e.category.isEmpty ? "reddit" : "r/\(e.category)"
            let id = e.link.split(separator: "/").dropLast(1).last.map(String.init) ?? e.link
            return NewsItem(id: "rd:\(id)", title: e.title, url: e.link, source: sub, score: 0, published: DateParse.parse(e.date))
        }
    }

    static func fetchRSS(_ feed: String) async throws -> [NewsItem] {
        let data = try await get(feed)
        let parser = FeedParser()
        let entries = parser.parse(data)
        let host = URL(string: feed)?.host?.replacingOccurrences(of: "www.", with: "").replacingOccurrences(of: "feeds.", with: "") ?? "rss"
        let source = (parser.feedTitle.isEmpty || parser.feedTitle.count > 18) ? host : parser.feedTitle
        return entries.prefix(25).map { e in
            NewsItem(id: "rss:" + (e.link.isEmpty ? e.title : e.link), title: e.title, url: e.link, source: source, score: 0, published: DateParse.parse(e.date))
        }
    }
}

extension Result where Failure == Error {
    init(catching body: () async throws -> Success) async {
        do { self = .success(try await body()) } catch { self = .failure(error) }
    }
}

/// Minimal RSS 2.0 / Atom parser.
final class FeedParser: NSObject, XMLParserDelegate {
    struct Entry { var title = ""; var link = ""; var category = ""; var date = "" }
    private(set) var feedTitle = ""
    private var entries: [Entry] = []
    private var current: Entry?
    private var text = ""
    private var inChannelTitle = false
    private var depth = 0
    private var element = ""

    func parse(_ data: Data) -> [Entry] {
        let p = XMLParser(data: data)
        p.delegate = self
        p.parse()
        return entries.filter { !$0.title.isEmpty && !$0.link.isEmpty }
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
        depth += 1
        element = name
        text = ""
        switch name {
        case "item", "entry": current = Entry()
        case "link":
            if current != nil, let href = attributes["href"] {
                let rel = attributes["rel"] ?? "alternate"
                if rel == "alternate" || current?.link.isEmpty == true { current?.link = href }
            }
        case "category":
            if current != nil, current?.category.isEmpty == true, let c = attributes["label"] ?? attributes["term"] { current?.category = c }
        default: break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }
    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) { text += String(data: CDATABlock, encoding: .utf8) ?? "" }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch name {
        case "title":
            if current != nil { current?.title = FeedParser.clean(t) }
            else if feedTitle.isEmpty { feedTitle = FeedParser.clean(t) }
        case "link":
            if current != nil, !t.isEmpty, current?.link.isEmpty == true { current?.link = t }
        case "pubDate", "published", "updated", "dc:date":
            if current != nil, current?.date.isEmpty == true { current?.date = t }
        case "item", "entry":
            if let c = current { entries.append(c) }
            current = nil
        default: break
        }
        depth -= 1
        text = ""
    }

    static func clean(_ s: String) -> String {
        var out = s.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        let entities = ["&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&apos;": "'", "&#8217;": "'", "&#8216;": "'", "&#8220;": "\"", "&#8221;": "\"", "&nbsp;": " "]
        for (k, v) in entities { out = out.replacingOccurrences(of: k, with: v) }
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
