import Foundation

/// Every model call's tokens, kept per model and day (usage.json beside the settings), with an estimated cost from a
/// price table you can edit. Remaining credits are not exposed by the standard Anthropic API key (only the Admin API
/// reports organisation spend), so what the settings can show is: what Morgan used, what that costs at the listed
/// prices, and the rate-limit headroom the last response reported.
@MainActor
final class LLMUsage: ObservableObject {
    static let shared = LLMUsage()
    struct Entry: Codable, Identifiable {
        var model: String
        var day: String                 // yyyy-MM-dd, local
        var calls: Int
        var input: Int
        var output: Int
        var cacheRead: Int
        var cacheWrite: Int
        var id: String { model + "|" + day }
        var tokens: Int { input + output + cacheRead + cacheWrite }
    }
    struct Totals { var calls = 0; var input = 0; var output = 0; var cost = 0.0; var unpriced: Set<String> = [] }

    struct OrgUsage {
        struct Model { var model: String; var input: Int; var cacheRead: Int; var cacheWrite: Int; var output: Int }
        var models: [Model]
        var costUSD: Double?
        var costLines: [(String, Double)]
        var fetchedAt: Date
    }
    @Published private(set) var org: OrgUsage?
    @Published private(set) var orgError = ""
    @Published private(set) var entries: [Entry] = []
    @Published private(set) var rateLimit: [String: String] = [:]      // anthropic-ratelimit-* from the last call
    @Published private(set) var lastCallAt: Date?
    static let file = Settings.dir.appendingPathComponent("usage.json")
    static let day: DateFormatter = { let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; return f }()

    private init() {
        if let d = try? Data(contentsOf: LLMUsage.file), let e = try? JSONDecoder().decode([Entry].self, from: d) { entries = e }
    }

    /// Called by the client after every successful call, from any thread.
    nonisolated static func record(model: String, input: Int, output: Int, cacheRead: Int = 0, cacheWrite: Int = 0, headers: [AnyHashable: Any]? = nil) {
        var limits: [String: String] = [:]
        for (k, v) in headers ?? [:] { if let ks = k as? String, ks.lowercased().hasPrefix("anthropic-ratelimit-") { limits[ks.lowercased()] = "\(v)" } }
        Task { @MainActor in shared.add(model: model, input: input, output: output, cacheRead: cacheRead, cacheWrite: cacheWrite, limits: limits) }
    }
    private func add(model: String, input: Int, output: Int, cacheRead: Int, cacheWrite: Int, limits: [String: String]) {
        let day = LLMUsage.day.string(from: Date())
        if let i = entries.firstIndex(where: { $0.model == model && $0.day == day }) {
            entries[i].calls += 1; entries[i].input += input; entries[i].output += output; entries[i].cacheRead += cacheRead; entries[i].cacheWrite += cacheWrite
        } else {
            entries.append(Entry(model: model, day: day, calls: 1, input: input, output: output, cacheRead: cacheRead, cacheWrite: cacheWrite))
        }
        if !limits.isEmpty { rateLimit = limits }
        lastCallAt = Date()
        if let d = try? JSONEncoder().encode(entries) { try? d.write(to: LLMUsage.file, options: .atomic) }
    }
    func reset() { entries = []; try? FileManager.default.removeItem(at: LLMUsage.file) }

    // MARK: prices ("model=in/out" in USD per million tokens, comma separated; the longest matching prefix wins)

    nonisolated static func price(for model: String, table: String) -> (input: Double, output: Double)? {
        var best: (Int, Double, Double)? = nil
        for part in table.split(separator: ",") {
            let kv = part.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            guard kv.count == 2 else { continue }
            let io = kv[1].split(separator: "/").map { Double($0.trimmingCharacters(in: .whitespaces)) }
            guard io.count == 2, let i = io[0], let o = io[1] else { continue }
            if model.lowercased().hasPrefix(kv[0].lowercased()), best == nil || kv[0].count > best!.0 { best = (kv[0].count, i, o) }
        }
        return best.map { (input: $0.1, output: $0.2) }
    }
    /// Estimated cost in USD; cache reads at a tenth of the input price, cache writes at a quarter more.
    nonisolated static func cost(_ e: Entry, table: String) -> Double? {
        guard let p = price(for: e.model, table: table) else { return nil }
        return (Double(e.input) * p.input + Double(e.output) * p.output + Double(e.cacheRead) * p.input * 0.1 + Double(e.cacheWrite) * p.input * 1.25) / 1_000_000
    }
    func totals(since: Date?, table: String) -> Totals {
        var t = Totals()
        let from = since.map { LLMUsage.day.string(from: $0) }
        for e in entries where from == nil || e.day >= from! {
            t.calls += e.calls; t.input += e.input + e.cacheRead + e.cacheWrite; t.output += e.output
            if let c = LLMUsage.cost(e, table: table) { t.cost += c } else { t.unpriced.insert(e.model) }
        }
        return t
    }
    func byModel(table: String) -> [(model: String, calls: Int, tokens: Int, cost: Double?)] {
        var m: [String: (Int, Int, Double?, Bool)] = [:]
        for e in entries {
            var cur = m[e.model] ?? (0, 0, 0, true)
            cur.0 += e.calls; cur.1 += e.tokens
            if let c = LLMUsage.cost(e, table: table), cur.3 { cur.2 = (cur.2 ?? 0) + c } else { cur.2 = nil; cur.3 = false }
            m[e.model] = cur
        }
        return m.map { (model: $0.key, calls: $0.value.0, tokens: $0.value.1, cost: $0.value.2) }.sorted { $0.tokens > $1.tokens }
    }
    var firstDay: String? { entries.map(\.day).min() }

    nonisolated static func compact(_ n: Int) -> String { n >= 1_000_000 ? String(format: "%.2fM", Double(n) / 1e6) : n >= 1000 ? String(format: "%.1fk", Double(n) / 1e3) : "\(n)" }
    nonisolated static func money(_ d: Double) -> String { d < 0.01 && d > 0 ? "<$0.01" : String(format: "$%.2f", d) }

    // MARK: the account's own report (Admin API; a regular key cannot ask)

    /// Tokens by model and cost for the last `days`, from Anthropic's organisation reports. Needs an Admin API key.
    func fetchOrg(adminKey: String, days: Int = 30) async {
        orgError = ""
        let key = adminKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { orgError = "No Admin API key."; return }
        let iso = ISO8601DateFormatter(); iso.formatOptions = [.withInternetDateTime]
        var utc = Calendar(identifier: .gregorian); utc.timeZone = TimeZone(identifier: "UTC")!
        let end = utc.startOfDay(for: Date().addingTimeInterval(86400))
        let start = utc.date(byAdding: .day, value: -days, to: end)!
        func get(_ path: String, _ query: [String: String]) async throws -> [[String: Any]] {
            var all: [[String: Any]] = []
            var page: String? = nil
            for _ in 0..<6 {
                var comps = URLComponents(string: "https://api.anthropic.com" + path)!
                var items = query.map { URLQueryItem(name: $0.key, value: $0.value) }
                if let page { items.append(URLQueryItem(name: "page", value: page)) }
                comps.queryItems = items
                var req = URLRequest(url: comps.url!)
                req.setValue(key, forHTTPHeaderField: "x-api-key"); req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
                let (data, resp) = try await URLSession.shared.data(for: req)
                let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
                guard (200..<300).contains(code) else { throw LLMError.http(code, String(data: data, encoding: .utf8) ?? "") }
                guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw LLMError.badResponse(String(data: data, encoding: .utf8) ?? "") }
                all += (obj["data"] as? [[String: Any]]) ?? []
                if (obj["has_more"] as? Bool) == true, let next = obj["next_page"] as? String { page = next } else { break }
            }
            return all
        }
        do {
            let usage = try await get("/v1/organizations/usage_report/messages", ["starting_at": iso.string(from: start), "ending_at": iso.string(from: end), "bucket_width": "1d", "group_by[]": "model", "limit": "31"])
            let models = LLMUsage.sumUsage(usage)
            var costUSD: Double? = nil
            var lines: [(String, Double)] = []
            do {
                let cost = try await get("/v1/organizations/cost_report", ["starting_at": iso.string(from: start), "ending_at": iso.string(from: end), "group_by[]": "description", "limit": "31"])
                let c = LLMUsage.sumCost(cost)
                costUSD = c.total; lines = c.lines
            } catch { orgError = "Usage fetched; the cost report failed: \(error.localizedDescription)" }
            org = OrgUsage(models: models, costUSD: costUSD, costLines: Array(lines.prefix(8)), fetchedAt: Date())
        } catch { orgError = "Could not fetch: \(error.localizedDescription)" }
    }

    // MARK: report parsing (pure, tested against the documented shapes)

    nonisolated static func sumUsage(_ buckets: [[String: Any]]) -> [OrgUsage.Model] {
        var models: [String: OrgUsage.Model] = [:]
        for bucket in buckets {
            for r in (bucket["results"] as? [[String: Any]]) ?? [] {
                let name = (r["model"] as? String) ?? "all models"
                var m = models[name] ?? OrgUsage.Model(model: name, input: 0, cacheRead: 0, cacheWrite: 0, output: 0)
                m.input += (r["uncached_input_tokens"] as? Int) ?? 0
                m.cacheRead += (r["cache_read_input_tokens"] as? Int) ?? 0
                m.output += (r["output_tokens"] as? Int) ?? 0
                if let cc = r["cache_creation"] as? [String: Any] { m.cacheWrite += cc.values.compactMap { $0 as? Int }.reduce(0, +) } else { m.cacheWrite += (r["cache_creation_input_tokens"] as? Int) ?? 0 }
                models[name] = m
            }
        }
        return models.values.sorted { $0.input + $0.output > $1.input + $1.output }
    }
    nonisolated static func sumCost(_ buckets: [[String: Any]]) -> (total: Double, lines: [(String, Double)]) {
        var total = 0.0
        var lines: [String: Double] = [:]
        for bucket in buckets {
            for r in (bucket["results"] as? [[String: Any]]) ?? [] {
                let raw = r["amount"]
                let cents = (raw as? NSNumber)?.doubleValue ?? Double((raw as? String) ?? "") ?? 0
                let usd = cents / 100                                                   // amounts come in the lowest currency unit
                total += usd
                lines[(r["description"] as? String) ?? "cost", default: 0] += usd
            }
        }
        return (total, lines.sorted { $0.value > $1.value }.map { ($0.key, $0.value) })
    }
    nonisolated static func parseUsageReport(_ data: Data) -> [OrgUsage.Model] {
        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return [] }
        return sumUsage((obj["data"] as? [[String: Any]]) ?? [])
    }
    nonisolated static func parseCostReport(_ data: Data) -> (total: Double, lines: [(String, Double)]) {
        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return (0, []) }
        return sumCost((obj["data"] as? [[String: Any]]) ?? [])
    }
}
