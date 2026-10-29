import Foundation

// The day map's vocabulary: what a node can be, what you were trying to do, and how each app's window is read into
// those terms. Everything here is deterministic and runs on every sample; the LLM only refines what these readers
// produce (a better summary, a sharper intent, a missed person), it never invents the structure.

/// What a node is. Activities are stretches of doing one thing; goals are the threads they belong to; the rest are the
/// things an activity touched, each with its own meaning.
enum NodeKind: String, CaseIterable {
    case activity, goal
    case tool          // an app: Slack, Arc, Warp, Claude Code
    case project       // a codebase or product you work in (a folder, a workspace)
    case repo          // owner/name on GitHub or similar
    case ticket        // ABC-1234, #42 (issue)
    case pr            // a pull request
    case person
    case channel       // a Slack channel or DM
    case org           // a Slack workspace or GitHub org: context, never a hub
    case site          // a web domain
    case page          // one web page
    case file          // a source file in an editor
    case doc           // a document, note or design file
    case search        // something you searched for
    case command       // a shell command family: git push, swift build
    case topic         // a theme named by the LLM or a Claude Code session title

    var label: String {
        switch self {
        case .activity: return "activity"; case .goal: return "goal"; case .tool: return "tool"; case .project: return "project"; case .repo: return "repo"
        case .ticket: return "ticket"; case .pr: return "pull request"; case .person: return "person"; case .channel: return "channel"; case .org: return "workspace"
        case .site: return "site"; case .page: return "page"; case .file: return "file"; case .doc: return "document"; case .search: return "search"
        case .command: return "command"; case .topic: return "topic"
        }
    }
    /// Kinds that tend to touch everything; the graph keeps them at the edge and never routes meaning through them.
    var isContext: Bool { self == .tool || self == .org || self == .site }
}

/// What you were trying to do. Guessed from the app family and the words on screen, then confirmed or corrected by the LLM.
enum Intent: String, CaseIterable {
    case coding, debugging, building, reviewing, communicating, researching, writing, planning, designing
    case assisting = "ai_assist"       // working with Claude
    case browsing, admin, unknown

    var label: String {
        switch self {
        case .coding: return "Coding"; case .debugging: return "Debugging"; case .building: return "Building & testing"; case .reviewing: return "Reviewing"
        case .communicating: return "Talking"; case .researching: return "Researching"; case .writing: return "Writing"; case .planning: return "Planning"
        case .designing: return "Designing"; case .assisting: return "With Claude"; case .browsing: return "Browsing"; case .admin: return "Ops & admin"; case .unknown: return "Unclear"
        }
    }
    static func parse(_ s: String) -> Intent? {
        let k = s.lowercased().trimmingCharacters(in: .whitespaces)
        if let i = Intent(rawValue: k) { return i }
        switch k {
        case "ai", "ai assist", "assisting", "with claude", "prompting": return .assisting
        case "chatting", "talking", "messaging", "communication": return .communicating
        case "testing", "build", "deploying", "ci": return .building
        case "reading", "learning", "research": return .researching
        case "design": return .designing
        case "ops", "devops", "administration", "configuring", "setup": return .admin
        case "code review", "review": return .reviewing
        case "programming", "implementing", "refactoring": return .coding
        case "fixing", "troubleshooting": return .debugging
        case "docs", "documenting", "note-taking": return .writing
        case "plan", "triage", "organising", "organizing": return .planning
        default: return nil
        }
    }
}

/// A thing an activity touched, with how it touched it.
struct DayEntity: Hashable {
    var kind: NodeKind
    var name: String
    var rel: String = "about"                 // uses (a tool) · in (a project) · about (the subject) · with (a person/channel) · mentions (in text)
    var weight: Double = 1
    var meta: [String: String] = [:]          // url, domain, path, repo, ext … (never part of identity)

    static func == (a: DayEntity, b: DayEntity) -> Bool { a.kind == b.kind && a.name.lowercased() == b.name.lowercased() }
    func hash(into h: inout Hasher) { h.combine(kind); h.combine(name.lowercased()) }
}

/// A relation between two things that holds regardless of activity: page → site, pr → repo, ticket → project, channel → workspace.
struct EntityLink: Hashable { var a: DayEntity; var b: DayEntity; var rel: String }

enum ToolFamily: String { case terminal, claudeCode, claudeApp, chat, browser, editor, notes, design, mail, calendar, dashboard, other }

/// One window, read: the activity key, what it was about, and a first guess at why.
struct Reading {
    var app: String
    var family: ToolFamily
    var cleanTitle: String                    // the activity's identity inside the app (channel, page, project…); spinners and counters removed
    var project: String                       // "" when the window does not say
    var intent: Intent
    var confidence: Double                    // 0.3 (family only) … 0.9 (a PR page, a build command)
    var entities: [DayEntity]
    var links: [EntityLink]
    var evidence: [String]                    // short redacted lines worth keeping: commands, prompts, searches, file names
    var label: String                         // one line without any LLM: "Claude Code · morgan", "Slack · #chennai-office"
}

enum DayMapParser {
    // MARK: app families

    static let terminalApps = ["warp", "terminal", "iterm", "ghostty", "kitty", "alacritty", "wezterm", "hyper"]
    static let browserApps = ["chrome", "arc", "safari", "firefox", "brave", "edge", "orion", "vivaldi", "opera", "dia", "comet", "zen"]
    static let editorApps = ["code", "cursor", "xcode", "zed", "intellij", "webstorm", "pycharm", "nova", "sublime", "windsurf", "android studio", "goland", "rider"]
    static let chatApps = ["slack", "discord", "teams", "telegram", "whatsapp", "messages", "zulip", "mattermost"]
    static let notesApps = ["notion", "textedit", "notes", "obsidian", "bear", "craft", "pages", "word", "google docs", "typora", "ulysses", "logseq"]
    static let designApps = ["figma", "sketch", "framer", "pixelmator", "photoshop", "illustrator"]
    static let mailApps = ["mail", "outlook", "spark", "superhuman", "mimestream"]

    static func family(of app: String) -> ToolFamily {
        let a = app.lowercased()
        if a == "claude" { return .claudeApp }
        if terminalApps.contains(where: { a.contains($0) }) { return .terminal }
        if browserApps.contains(where: { a == $0 || a.contains($0) }) { return .browser }
        if chatApps.contains(where: { a.contains($0) }) { return .chat }
        if editorApps.contains(where: { a == $0 || a.contains($0) }) { return .editor }
        if notesApps.contains(where: { a.contains($0) }) { return .notes }
        if designApps.contains(where: { a.contains($0) }) { return .design }
        if mailApps.contains(where: { a == $0 || a.hasPrefix($0) }) { return .mail }
        if a.contains("calendar") || a.contains("fantastical") { return .calendar }
        return .other
    }

    /// Folders that are containers, not projects.
    static let genericFolders: Set<String> = ["code", "src", "source", "projects", "my-projects", "repos", "repo", "work", "dev", "documents", "desktop", "downloads",
                                              "home", "~", "", "tmp", "var", "opt", "usr", "library", "applications", "users", "node_modules", "build", "dist", "scripts", "docs",
                                              "handoffs", "general-use", "required", "scratch", "untitled", "new folder", "archive", "backup", "misc", "temp"]
    /// Claude Code's footer and status lines, never content.
    static let chromeMarks = ["⏵⏵", "awaiting input", "esc to interrupt", "shift+tab to cycle", "bypass permissions", "auto mode on", "? for shortcuts", "for agents", "↓ to manage",
                              "accept edits on", "plan mode on", "to cycle", "ctrl+", "⏺", "tokens", "✻ ", "✶ ", "✢ ", "· esc", "esc to cancel", "press enter", "return to send"]
    static func isChrome(_ line: String) -> Bool {
        let l = line.lowercased()
        return chromeMarks.contains { l.contains($0.lowercased()) } || l.trimmingCharacters(in: .whitespaces).count < 2
    }
    /// Text Claude Code injected itself (task notifications, system reminders), never something the user typed.
    static func isInjected(_ s: String) -> Bool {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.hasPrefix("<") || t.contains("<task-notification>") || t.contains("<system-reminder>") || t.contains("<local-command") || t.contains("<command-name>")
    }
    /// A terminal's last line when nothing was typed: the prompt itself, a progress counter, a shell banner.
    static func isShellNoise(_ s: String, app: String) -> Bool {
        guard family(of: app) == .terminal || app.lowercased().contains("terminal") else { return false }
        let t = s.trimmingCharacters(in: .whitespaces)
        if t.isEmpty { return true }
        return first(#"git:\(|@[\w.-]+:[~/]|^\d+%|\d+% \(|^Starting |^Receiving objects|^Resolving deltas|^Counting objects|^remote:|^v\d+\.\d+(\.\d+)? [~/]|^Last login|^\[?\d{1,2}:\d{2}(:\d{2})?\]? *$"#, in: t) != nil
    }
    static let spinnerGlyphs = Set("✳✶✻✽✢·*⏺◐◑◒◓⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏●○◉◎✦✧✺✹✸✷✵✴⚡☼☀")
    /// "◐ morgan" → "morgan"; "✳ Application setup" → "Application setup"; returns whether a spinner was there.
    static func stripSpinner(_ t: String) -> (String, Bool) {
        var s = Substring(t.trimmingCharacters(in: .whitespaces))
        var had = false
        while let f = s.first, spinnerGlyphs.contains(f) || f == " " { s.removeFirst(); had = had || spinnerGlyphs.contains(f) }
        return (String(s).trimmingCharacters(in: .whitespaces), had)
    }

    // MARK: regex helpers

    nonisolated(unsafe) private static var cache: [String: NSRegularExpression] = [:]
    private static let cacheLock = NSLock()
    static func re(_ p: String) -> NSRegularExpression? {
        cacheLock.lock(); defer { cacheLock.unlock() }
        if let r = cache[p] { return r }
        let r = try? NSRegularExpression(pattern: p)
        if let r { cache[p] = r }
        return r
    }
    static func matches(_ pattern: String, in s: String) -> [[String]] {
        guard let r = re(pattern) else { return [] }
        return r.matches(in: s, range: NSRange(s.startIndex..., in: s)).map { m in
            (0..<m.numberOfRanges).map { Range(m.range(at: $0), in: s).map { String(s[$0]) } ?? "" }
        }
    }
    static func first(_ pattern: String, in s: String) -> [String]? { matches(pattern, in: s).first }
    static func replacing(_ pattern: String, in s: String, with t: String) -> String {
        guard let r = re(pattern) else { return s }
        return r.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: t)
    }

    static let ticketDeny: Set<String> = ["UTF", "SHA", "ISO", "RFC", "GPT", "AES", "RSA", "MD", "HTTP", "IPV", "TLS", "SSL", "GMT", "UTC", "IST", "COVID", "OAUTH", "XML", "JSON", "CSS", "ES", "EC", "IEEE", "ARM", "X", "RTX", "GTX", "USB", "HDMI", "WIFI", "IOS", "PKCS"]
    /// Tickets anywhere in text: ABC-1234, ABC-100. Not SHA-256.
    static func tickets(in s: String) -> [String] {
        matches(#"\b([A-Z][A-Z0-9]{1,6}-\d{1,6})\b"#, in: s).map { $0[1] }.filter { t in
            let prefix = String(t.split(separator: "-")[0]); return !ticketDeny.contains(prefix)
        }
    }
    static let repoDenyFirst: Set<String> = ["src", "scripts", "docs", "usr", "users", "etc", "var", "tmp", "lib", "bin", "home", "dev", "opt", "sources", "tests", "test", "build", "node_modules", "api", "v1", "v2", "app", "pages", "components", "assets", "public", "static", "images", "img", "css", "js",
                                              "release", "releases", "feature", "features", "hotfix", "bugfix", "fix", "chore", "refs", "origin", "upstream", "heads", "tags", "remotes", "main", "master", "develop", "staging", "prod", "production"]
    /// A reader's label with nothing dangling ("Code · " → "Code").
    static func tidyLabel(_ s: String) -> String {
        var t = s.trimmingCharacters(in: .whitespaces)
        while t.hasSuffix("·") { t = String(t.dropLast()).trimmingCharacters(in: .whitespaces) }
        return t
    }
    /// The wrappers Claude Code puts around pasted text (`<pasted_content id="…">…</pasted_content>`) are not what was typed.
    static func stripWrappers(_ s: String) -> String {
        guard s.contains("pasted_content") else { return s }
        return s.replacingOccurrences(of: #"</?pasted_content[^>]*(?:>|$)"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"[ \t]{2,}"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
    }
    static let fileExts = ["swift", "py", "js", "ts", "tsx", "jsx", "go", "rs", "rb", "java", "kt", "md", "json", "yaml", "yml", "toml", "sh", "css", "html", "sql", "c", "h", "cpp", "m", "mm", "txt", "png", "jpg", "svg", "pdf", "xml", "plist", "lock", "cfg", "ini", "env", "scss", "vue", "svelte", "php", "cs", "dart", "ex", "exs", "erl", "hs", "lua", "pl", "r", "scala", "zig", "gradle", "proto"]
    /// owner/repo mentions (in prompts, commands, titles) that are not paths or files.
    static func repos(in s: String) -> [String] {
        matches(#"(?<![\w./@-])([A-Za-z0-9][\w-]{0,38})/([A-Za-z0-9][\w.-]{0,80})(?![\w/])"#, in: s).compactMap { m in
            let a = m[1], b = m[2]
            guard !repoDenyFirst.contains(a.lowercased()), a.count >= 2, b.count >= 2, !b.hasSuffix(".") else { return nil }
            if let dot = b.lastIndex(of: "."), fileExts.contains(String(b[b.index(after: dot)...]).lowercased()) { return nil }
            if a.first!.isNumber || a.lowercased() == "and" || a.lowercased() == "or" { return nil }
            return "\(a)/\(b)"
        }
    }
    /// #channels and @people mentioned in free text.
    static func mentions(in text: String) -> [DayEntity] {
        var out: [DayEntity] = []
        for w in text.split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "," || $0 == "(" || $0 == ")" }) {
            let t = w.trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?[]\"'<>"))
            if t.hasPrefix("#"), t.count > 3, t.dropFirst().first?.isLetter == true, !t.contains("include"), !t.contains("/") { out.append(DayEntity(kind: .channel, name: t.lowercased(), rel: "mentions")) }
            if t.hasPrefix("@"), t.count > 2, t.dropFirst().first?.isLetter == true, !t.contains(".") { out.append(DayEntity(kind: .person, name: String(t.dropFirst()), rel: "mentions", weight: 1.5)) }
        }
        return out
    }
    /// "alpha.one", "Alpha One", "@alpha" and "Alpha K" are one person: compare letters only, then first names.
    static func sameName(_ a: String, _ b: String) -> Bool {
        func norm(_ s: String) -> String { s.lowercased().filter { $0.isLetter || $0.isNumber } }
        func tokens(_ s: String) -> [String] { s.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init).filter { !$0.isEmpty } }
        let na = norm(a), nb = norm(b)
        guard !na.isEmpty, !nb.isEmpty else { return false }
        if na == nb || (na.count >= 5 && (na.hasPrefix(nb) || nb.hasPrefix(na))) { return true }
        let ta = tokens(a), tb = tokens(b)
        if ta.count > 1, ta.count == tb.count, Set(ta) == Set(tb), ta.contains(where: { $0.count >= 3 }) { return true }   // "J-Omicron" / "Omicron J"
        guard let fa = ta.first, let fb = tb.first, fa.count >= 3 else { return false }
        // Epsilon / Epsilom, Betatwo / Beta Two: the same first name within one letter, or run together
        let firstMatch = fa == fb || (fa.count >= 6 && fb.count >= 6 && oneEditApart(fa, fb)) || (ta.count > 1 && fb == ta[0] + ta[1]) || (tb.count > 1 && fa == tb[0] + tb[1])
        guard firstMatch else { return false }
        return ta.count == 1 || tb.count == 1 || (ta.count > 1 && tb.count > 1 && (ta[1].hasPrefix(String(tb[1].prefix(1))) || tb[1].hasPrefix(String(ta[1].prefix(1)))))
    }
    static func oneEditApart(_ a: String, _ b: String) -> Bool {
        guard abs(a.count - b.count) <= 1 else { return false }
        if a.count == b.count { return zip(a, b).filter { $0 != $1 }.count == 1 }
        let (long, short) = a.count > b.count ? (Array(a), Array(b)) : (Array(b), Array(a))
        var i = 0, j = 0, skipped = false
        while i < long.count && j < short.count { if long[i] == short[j] { i += 1; j += 1 } else if skipped { return false } else { skipped = true; i += 1 } }
        return true
    }
    static func looksLikeFolder(_ s: String) -> Bool {
        guard !s.isEmpty, s.count <= 40, !s.contains(" "), s.first?.isLetter == true else { return false }     // ".env" is a file, not a project
        guard !s.lowercased().hasPrefix("scratch-"), !genericFolders.contains(s.lowercased()) else { return false }
        return s.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" || $0 == "." }
    }
    static let notPeople: Set<String> = ["keka", "thinkspace", "excalidraw", "chatgpt", "claude", "siri", "google calendar", "google drive", "jira", "jira cloud", "github", "gitlab", "slackbot", "zoom", "polly", "notion", "figma", "asana", "loom", "trello", "zapier",
                                         "linear", "sentry", "datadog", "pagerduty", "giphy", "google meet", "outlook calendar", "hubspot", "salesforce", "intercom", "statuspage", "workflow builder", "standuply", "geekbot", "donut",
                                         "claude", "claude code", "copilot", "chatgpt", "gemini", "morgan", "hatch", "flock", "hawk", "release calendar", "aravind s"]
    /// A person's name, not a page or channel title that happens to be capitalised: one to four words, each name-like
    /// (Capitalised, ALL CAPS, an initial, or a short lowercase handle on its own), no digits, no camelCase, no hyphen
    /// chains, and none of the common nouns that make "Sample Daily Standup" or "Sample Features" a place, not a person.
    static func looksLikePersonName(_ s: String) -> Bool {
        let t = s.trimmingCharacters(in: .whitespaces)
        guard t.count >= 2, t.count <= 40, !notPeople.contains(t.lowercased()), !t.lowercased().hasSuffix("calendar"),
              !t.contains(where: \.isNumber), !t.contains("/"), !t.contains("_"), !t.contains("@"), !t.contains("-") else { return false }
        let words = t.split(separator: " ").map(String.init)
        guard (1...4).contains(words.count) else { return false }
        if words.count == 1 { return !nameStops.contains(t.lowercased()) && first(#"^(?:[a-z]{3,16}|[A-Z][a-z'’]{1,20}|[A-Z]{2,12}|(?:Mc|Mac|De|O')[A-Z][a-z]+)$"#, in: t) != nil }
        for w in words {
            if nameStops.contains(w.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ".,"))) { return false }
            guard first(#"^(?:[A-Z][a-z'’]*\.?|[A-Z]{1,12}\.?|(?:Mc|Mac|De|Di|La|Le|Van|Von|O')[A-Z][a-z]+)$"#, in: w) != nil else { return false }
        }
        return true
    }
    /// Words that never sit in a person's name: they mark channels, canvases, pages and products read as people.
    static let nameStops: Set<String> = ["request", "requests", "standup", "release", "releases", "feature", "features", "workspace", "test", "tests", "testing", "daily", "weekly", "check", "ask", "website", "web",
        "calendar", "dashboard", "map", "maps", "protocol", "readme", "rule", "rules", "atlas", "agent", "agents", "analysis", "common", "backend", "frontend", "api", "rest", "architect", "architecture", "associate",
        "recovery", "codes", "code", "model", "context", "review", "document", "doc", "docs", "page", "pages", "ticket", "tickets", "meeting", "sync", "notes", "note", "plan", "design", "deploy", "build", "bug", "issue",
        "pr", "pull", "merge", "config", "settings", "server", "client", "agenda", "report", "summary", "thread", "channel", "canvas", "huddle", "list", "board", "team", "group", "project", "sprint", "task", "todo", "poll",
        "update", "status", "candidate", "interview", "feedback", "resume", "profile", "member", "staff", "app", "apps", "application", "dependency", "dependencies", "reputation", "operations", "placeholder", "platform",
        "cloud", "functions", "function", "transport", "whiteboard", "system", "plus", "assessments", "assessment", "frequency", "contact", "competitor", "lambda", "aws", "google", "amazon", "jira", "slack", "github",
        "new", "the", "and", "for", "with", "of", "in", "on", "to", "my", "your", "our", "inc", "ltd", "llc", "pvt", "chat", "chatgpt", "gpt", "ai", "bot", "search", "home", "login", "sign", "untitled", "general", "random",
        "announcements", "help", "support", "sales", "marketing", "engineering", "product", "hr", "finance", "ops", "devops", "qa", "hotel", "regency", "hyatt", "office", "invoice", "order", "cart", "checkout"]
    static func projectFromPath(_ path: String) -> String {
        var p = path.trimmingCharacters(in: CharacterSet(charactersIn: " \"'"))
        while p.hasSuffix("/") { p.removeLast() }
        let parts = p.split(separator: "/").map(String.init)
        // ~/code/example-org/example-repo → example-repo; ~/code → "" (a container); ~/my-projects/morgan → morgan
        for part in parts.reversed() where !genericFolders.contains(part.lowercased()) && !part.hasPrefix("..") && part != "~" {
            return part
        }
        return ""
    }
    static let errorMarks = ["error:", "error[", "exception", "traceback", "failed", "fatal:", "panic:", "segmentation fault", "cannot find", "undefined is not", "not found", "✗", "❌", "assertion"]
    static func hasErrors(_ lines: [String]) -> Bool { lines.contains { l in let s = l.lowercased(); return errorMarks.contains { s.contains($0) } } }

    // MARK: the readers

    /// Read one window into the map's terms. `typed` are what you typed/copied in this window (already scrubbed);
    /// `knownProjects` are folder names seen before (Claude Code's tab titles are checked against them).
    static func read(app: String, title rawTitle: String, url: String = "", lines rawLines: [String], typed: [String] = [], knownProjects: Set<String> = []) -> Reading {
        let fam = family(of: app)
        let lines = rawLines.filter { !isChrome($0) }
        let typedClean = typed.filter { !isChrome($0) && $0.trimmingCharacters(in: .whitespacesAndNewlines).count >= 2 }
        var r = Reading(app: app, family: fam, cleanTitle: rawTitle, project: "", intent: .unknown, confidence: 0.3, entities: [DayEntity(kind: .tool, name: app, rel: "uses", weight: 0.5)], links: [], evidence: [], label: app)
        func add(_ e: DayEntity) {
            var e = e
            e.name = e.name.trimmingCharacters(in: CharacterSet(charactersIn: " \t-–—·|\"'"))
            guard e.name.count >= 2, e.name.count <= 80, !e.name.contains("[") else { return }
            if let i = r.entities.firstIndex(of: e) { r.entities[i].weight = max(r.entities[i].weight, e.weight); if r.entities[i].rel == "mentions" { r.entities[i].rel = e.rel } }
            else { r.entities.append(e) }
        }
        func link(_ a: DayEntity, _ b: DayEntity, _ rel: String) { r.links.append(EntityLink(a: a, b: b, rel: rel)) }
        func evidence(_ s: String) {
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            guard t.count >= 3, !r.evidence.contains(t) else { return }
            r.evidence.append(String(t.prefix(160)))
        }
        func setProject(_ p: String, weight: Double = 1.5) {
            let name = p.trimmingCharacters(in: .whitespaces)
            guard looksLikeFolder(name) || knownProjects.contains(name.lowercased()), !genericFolders.contains(name.lowercased()) else { return }
            r.project = name.lowercased() == name ? name : name
            add(DayEntity(kind: .project, name: name, rel: "in", weight: weight))
        }

        switch fam {
        case .terminal:
            let (t, hadSpinner) = stripSpinner(rawTitle)
            let shellTitle = t.contains("@") || t.contains("/") || t.hasPrefix("~") || t.lowercased().hasSuffix("zsh") || t.lowercased().hasSuffix("bash") || t.lowercased().hasSuffix("fish")
            let claudeHere = hadSpinner || (!shellTitle && (rawLines.contains(where: isChrome) || knownProjects.contains(t.lowercased())))
            if claudeHere {
                r.family = .claudeCode
                r.entities[0] = DayEntity(kind: .tool, name: "Claude Code", rel: "uses", weight: 0.5)
                r.intent = .assisting; r.confidence = 0.8
                if knownProjects.contains(t.lowercased()) || (looksLikeFolder(t) && t.lowercased() == t) { setProject(t); r.cleanTitle = "claude:\(t.lowercased())"; r.label = "Claude Code · \(t)" }
                else { r.cleanTitle = "claude:\(t.lowercased())"; r.label = "Claude Code · \(t)"; if !t.isEmpty, t.lowercased() != "claude code", t.lowercased() != "claude" { add(DayEntity(kind: .topic, name: t, rel: "about", weight: 1.2)) } }
                for p in typedClean { evidence("prompt: " + p.replacingOccurrences(of: "\n", with: " ")) }
                if hasErrors(lines) { r.intent = .debugging; r.confidence = 0.6 }
            } else {
                // a shell: "user@host:~/code", "~/my-projects/morgan — zsh", "morgan"
                var path = ""
                if let m = first(#"((?:~|/)[^\s—–]*)"#, in: t) { path = m[1] }
                else if let m = first(#":([^\s]+)$"#, in: t) { path = m[1] }
                let proj = projectFromPath(path)
                r.cleanTitle = path.isEmpty ? "shell:\(t.lowercased())" : "shell:\(path)"
                r.label = path.isEmpty ? "Terminal" : "Terminal · \(path)"
                if !proj.isEmpty { setProject(proj); r.entities[r.entities.count - 1].meta["path"] = path }
                r.intent = .coding; r.confidence = 0.45
                var sawBuild = false, sawVCS = false, sawOps = false
                for line in lines {
                    // a command after a prompt, or a bare command line
                    guard let m = first(#"(?:^|[%$❯>]\s+)((?:sudo\s+)?(?:git|gh|swift|swiftc|xcodebuild|npm|pnpm|yarn|bun|node|deno|python3?|pip3?|pytest|docker|kubectl|helm|make|cargo|go|brew|ssh|scp|curl|wget|rsync|aws|gcloud|az|terraform|ansible|vercel|fly|heroku|open|\./[\w./-]+|cd|ls|rm|mv|cp|mkdir|cat|grep|rg|find|sed|awk|chmod|chown|kill|pkill|ps|tail|less|vim|nvim|code|cursor|claude)\b[^|&;#]{0,80})"#, in: line) else { continue }
                    let cmd = m[1].trimmingCharacters(in: .whitespaces)
                    let words = cmd.split(separator: " ").map(String.init)
                    guard let head = words.first else { continue }
                    let fam = (head == "sudo" && words.count > 1) ? words[1] : head
                    let sub = words.count > 1 ? words[1] : ""
                    let family: String
                    switch fam {
                    case "git", "gh": family = sub.isEmpty ? fam : "\(fam) \(sub)"; sawVCS = true
                    case "swift", "xcodebuild", "make", "cargo", "go", "npm", "pnpm", "yarn", "bun", "pytest":
                        family = sub.isEmpty ? fam : "\(fam) \(sub)"
                        if ["build", "test", "run", "start", "dev", "install", "ci"].contains(sub) || fam == "make" || fam == "xcodebuild" || fam == "pytest" { sawBuild = true }
                    case "docker", "kubectl", "helm", "ssh", "scp", "rsync", "aws", "gcloud", "az", "terraform", "ansible", "brew", "vercel", "fly", "heroku", "chmod", "chown", "kill", "pkill": family = sub.isEmpty ? fam : "\(fam) \(sub)"; sawOps = true
                    default:
                        if fam.hasPrefix("./") { family = fam; if fam.contains("build") || fam.contains("test") { sawBuild = true } } else { continue }
                    }
                    add(DayEntity(kind: .command, name: family, rel: "about", weight: 0.8))
                    evidence("$ " + cmd)
                    for repo in repos(in: cmd) where cmd.contains("clone") || fam == "gh" { add(DayEntity(kind: .repo, name: repo, rel: "about", weight: 1.5)); if r.project.isEmpty { setProject(String(repo.split(separator: "/").last ?? "")) } }
                }
                if hasErrors(lines) { r.intent = .debugging; r.confidence = 0.7 }
                else if sawBuild { r.intent = .building; r.confidence = 0.75 }
                else if sawOps && !sawVCS { r.intent = .admin; r.confidence = 0.6 }
                else if sawVCS { r.intent = .coding; r.confidence = 0.6 }
                for p in typedClean where p.count > 3 && !p.hasPrefix("$ ") { evidence("$ " + p) }
            }
            for m in matches(#"\b(?:PR|pull request)\s?#(\d{2,6})\b"#, in: ([rawTitle] + lines + typedClean).joined(separator: "\n")) { add(DayEntity(kind: .pr, name: "#" + m[1], rel: "about", weight: 1.3)) }

        case .chat:
            var t = rawTitle.replacingOccurrences(of: " - Slack", with: "").replacingOccurrences(of: " | Slack", with: "")
            t = replacing(#"\s*[-–]\s*\d+ new items?"#, in: t, with: "")
            t = replacing(#"^\(\d+\)\s*"#, in: t, with: "")
            let parts = t.components(separatedBy: " - ").map { $0.trimmingCharacters(in: .whitespaces) }
            var target = parts.first ?? ""
            let workspace = parts.count >= 2 ? parts[1] : ""
            let homeViews: Set<String> = ["threads", "activity", "later", "drafts & sent", "search", "home", "dms", "mentions & reactions", "saved items", "unreads", "all unreads", "canvases", "files", "people & user groups", "huddles"]
            var who: DayEntity?
            if target.contains("(Channel)") { target = target.replacingOccurrences(of: "(Channel)", with: "").trimmingCharacters(in: .whitespaces); who = DayEntity(kind: .channel, name: "#" + target.lowercased(), rel: "with", weight: 2) }
            else if target.contains("(DM)") || target.contains("(Direct message)") {
                target = replacing(#"\s*\((?:DM|Direct message)\)"#, in: target, with: "").trimmingCharacters(in: .whitespaces)
                who = notPeople.contains(target.lowercased()) ? DayEntity(kind: .tool, name: target, rel: "uses", weight: 0.5) : DayEntity(kind: .person, name: target, rel: "with", weight: 2.5)   // a bot's DM is a tool, not a person
            }
            else if target.hasPrefix("#") { who = DayEntity(kind: .channel, name: target.lowercased(), rel: "with", weight: 2) }
            else if homeViews.contains(target.lowercased()) { who = nil }
            else if looksLikePersonName(target) { who = DayEntity(kind: .person, name: target, rel: "with", weight: 2.5) }
            else if !target.isEmpty, !target.lowercased().contains("slack") { who = DayEntity(kind: .channel, name: "#" + target.lowercased(), rel: "with", weight: 2) }
            if let who {
                add(who)
                r.cleanTitle = "\(who.kind.rawValue):\(who.name.lowercased())"; r.label = "\(app) · \(who.name)"
                if !workspace.isEmpty, workspace.lowercased() != "slack" { let org = DayEntity(kind: .org, name: workspace, rel: "context", weight: 0.3); link(who, org, "in") }
            } else { r.cleanTitle = "view:\(target.lowercased())"; r.label = "\(app) · \(target)" }
            r.intent = .communicating; r.confidence = 0.85
            let name = #"[A-Z][a-zA-Z'’.-]+(?: [A-Z][a-zA-Z'’.-]+){0,2}"#
            for line in lines {
                for m in matches("^(\(name))\\s{1,4}(?:\\d{1,2}:\\d{2}(?:\\s?[AP]M)?|[A-Z]{2,4}$)", in: line) where !["Today", "Yesterday", "New", "Slack", "Thread", "Reply"].contains(m[1]) && looksLikePersonName(m[1]) {
                    let p = DayEntity(kind: .person, name: m[1], rel: "with", weight: 1.5); add(p)
                    if let who, who.kind == .channel { link(p, who, "in") }
                }
                for m in matches("(#[a-z][\\w-]{2,})", in: line) where !line.contains("include") { add(DayEntity(kind: .channel, name: m[1], rel: "mentions", weight: 0.6)) }
            }
            for p in typedClean { evidence("said: " + p.replacingOccurrences(of: "\n", with: " ")); for e in mentions(in: p) { add(e) } }
            for t in tickets(in: (lines + typedClean).joined(separator: "\n")) { add(DayEntity(kind: .ticket, name: t, rel: "about", weight: 1.2)) }

        case .browser:
            var page = rawTitle
            for suffix in [" - Google Chrome", " — Google Chrome", " - Arc", " — Arc", " - Safari", " — Safari", " — Mozilla Firefox", " - Mozilla Firefox", " - Brave", " — Brave", " - Microsoft Edge", " - Orion", " – Arc"] { if page.hasSuffix(suffix) { page = String(page.dropLast(suffix.count)) } }
            page = replacing(#"^\(\d+\)\s*"#, in: page, with: "").trimmingCharacters(in: .whitespaces)
            var domain = ""
            if let u = URL(string: url), let h = u.host { domain = h.hasPrefix("www.") ? String(h.dropFirst(4)) : h }
            r.intent = .browsing; r.confidence = 0.4
            var pageEntity: DayEntity? = nil
            if let m = first(#"^(.*?) · Pull Request #(\d+) · ([\w.-]+/[\w.-]+)"#, in: page) {
                let pr = DayEntity(kind: .pr, name: "#" + m[2], rel: "about", weight: 2, meta: ["repo": m[3], "title": String(m[1].prefix(80))]), repo = DayEntity(kind: .repo, name: m[3], rel: "about", weight: 1.2)
                add(pr); add(repo); link(pr, repo, "in"); setProject(String(m[3].split(separator: "/").last ?? ""), weight: 1)
                r.cleanTitle = "pr:\(m[3])#\(m[2])"; r.label = "PR #\(m[2]) · \(m[3])"; r.intent = .reviewing; r.confidence = 0.9; evidence("PR #\(m[2]): \(m[1])"); domain = domain.isEmpty ? "github.com" : domain
            } else if let m = first(#"^(.*?) · Issue #(\d+) · ([\w.-]+/[\w.-]+)"#, in: page) {
                let is_ = DayEntity(kind: .ticket, name: "#" + m[2], rel: "about", weight: 2, meta: ["repo": m[3], "title": String(m[1].prefix(80))]), repo = DayEntity(kind: .repo, name: m[3], rel: "about", weight: 1.2)
                add(is_); add(repo); link(is_, repo, "in"); setProject(String(m[3].split(separator: "/").last ?? ""), weight: 1)
                r.cleanTitle = "issue:\(m[3])#\(m[2])"; r.label = "Issue #\(m[2]) · \(m[3])"; r.intent = .planning; r.confidence = 0.8; evidence("Issue #\(m[2]): \(m[1])"); domain = domain.isEmpty ? "github.com" : domain
            } else if let m = first(#"^([\w.-]+/[\w.-]+)(?:: (.*))?$"#, in: page), repos(in: m[1]).count == 1 {
                let repo = DayEntity(kind: .repo, name: m[1], rel: "about", weight: 2, meta: ["desc": String(m[2].prefix(100))]); add(repo); setProject(String(m[1].split(separator: "/").last ?? ""), weight: 1)
                r.cleanTitle = "repo:\(m[1])"; r.label = "GitHub · \(m[1])"; r.intent = .researching; r.confidence = 0.7; domain = domain.isEmpty ? "github.com" : domain
            } else if let t = tickets(in: page).first, page.lowercased().contains("jira") || page.contains("[") || domain.contains("atlassian") {
                let tk = DayEntity(kind: .ticket, name: t, rel: "about", weight: 2, meta: ["title": String(page.prefix(100))]); add(tk)
                r.cleanTitle = "ticket:\(t)"; r.label = "Jira · \(t)"; r.intent = .planning; r.confidence = 0.8; evidence(page); domain = domain.isEmpty ? "atlassian.net" : domain
            } else if let m = first(#"^(.*?) - Google (Docs|Sheets|Slides|Drive)$"#, in: page) {
                let d = DayEntity(kind: .doc, name: String(m[1].prefix(80)), rel: "about", weight: 2, meta: ["app": "Google \(m[2])"]); add(d)
                r.cleanTitle = "doc:\(m[1].lowercased())"; r.label = "Google \(m[2]) · \(m[1])"; r.intent = m[2] == "Drive" ? .admin : .writing; r.confidence = 0.8; domain = domain.isEmpty ? "docs.google.com" : domain
            } else if page.lowercased().hasSuffix("- notion") || page.lowercased().hasSuffix("| notion") {
                let n = String(page.dropLast(8)).trimmingCharacters(in: .whitespaces); let d = DayEntity(kind: .doc, name: String(n.prefix(80)), rel: "about", weight: 2, meta: ["app": "Notion"]); add(d)
                r.cleanTitle = "doc:\(n.lowercased())"; r.label = "Notion · \(n)"; r.intent = .writing; r.confidence = 0.7
            } else if page.contains("MORGAN · day map") || page.lowercased() == "dashboard" && (domain.isEmpty || domain.contains("127.0.0.1") || domain.contains("localhost")) {
                r.entities[0] = DayEntity(kind: .tool, name: "Morgan dashboard", rel: "uses", weight: 0.5)
                r.cleanTitle = "page:morgan-dashboard"; r.label = "Morgan · day map"; r.intent = .reviewing; r.confidence = 0.6; r.family = .dashboard; setProject("morgan", weight: 0.8)
            } else if !page.isEmpty {
                var p = page
                for suf in [" - Stack Overflow", " | MDN", " - YouTube", " / X", " - Wikipedia", " - Medium", " | Hacker News", " - Google Search", " | Figma", " - Figma"] { if p.hasSuffix(suf) { p = String(p.dropLast(suf.count)) } }
                let lower = page.lowercased()
                if lower.contains("stack overflow") || lower.contains("| mdn") || lower.contains("documentation") || lower.contains(" docs") || lower.hasPrefix("docs") || domain.hasPrefix("docs.") || domain.contains("developer.") || lower.contains("tutorial") || lower.contains("how to") { r.intent = .researching; r.confidence = 0.65 }
                else if lower.hasSuffix("- google search") || lower.contains(" - search") || lower.contains("search results") { r.intent = .researching; r.confidence = 0.7; add(DayEntity(kind: .search, name: String(p.prefix(80)), rel: "about", weight: 1.5)) }
                else if lower.contains("youtube") || lower.contains("netflix") || lower.contains("twitter") || lower.contains(" / x") || lower.contains("reddit") || lower.contains("instagram") { r.intent = .browsing; r.confidence = 0.7 }
                else if lower.contains("figma") { r.intent = .designing; r.confidence = 0.7 }
                else if lower.contains("pull request") || lower.contains("merge request") || lower.contains("code review") { r.intent = .reviewing; r.confidence = 0.6 }
                else if lower.contains("mail") || lower.contains("inbox") { r.intent = .communicating; r.confidence = 0.6 }
                else if lower.contains("calendar") || lower.contains("meet") || lower.contains("zoom") { r.intent = .communicating; r.confidence = 0.5 }
                pageEntity = DayEntity(kind: .page, name: String(p.prefix(80)), rel: "about", weight: 1.2, meta: ["url": String(url.prefix(200)), "domain": domain])
                add(pageEntity!)
                r.cleanTitle = "page:\(p.lowercased().prefix(60))"; r.label = "\(app) · \(p.prefix(50))"
            }
            if !domain.isEmpty, !domain.contains("localhost"), !domain.contains("127.0.0.1") {
                let site = DayEntity(kind: .site, name: domain, rel: "context", weight: 0.4)
                if let pe = pageEntity { link(pe, site, "on") } else if let subject = r.entities.first(where: { [.pr, .repo, .ticket, .doc].contains($0.kind) }) { link(subject, site, "on") }
            }
            for t in typedClean {
                let s = t.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
                let words = s.split(separator: " ").count
                let domainLike = words == 1 && first(#"^[a-z0-9-]+(\.[a-z0-9-]+)+(/\S*)?$"#, in: s.lowercased()) != nil
                let searchy = !s.hasPrefix("copied:") && s.count <= 60 && words <= 6 && !s.contains("://") && !s.hasSuffix(".") && !s.contains(". ") && r.family != .dashboard && !domainLike
                if domainLike { let host = String(s.lowercased().split(separator: "/").first ?? Substring(s)); add(DayEntity(kind: .site, name: host, rel: "about", weight: 1)); evidence("went to: " + s) }
                else if searchy { add(DayEntity(kind: .search, name: s, rel: "about", weight: 1.3)); evidence("searched: " + s); if r.intent == .browsing { r.intent = .researching; r.confidence = max(r.confidence, 0.6) } }
                else { evidence((s.hasPrefix("copied:") ? "" : "typed: ") + s) }
                for repo in repos(in: s) { add(DayEntity(kind: .repo, name: repo, rel: "mentions", weight: 1)) }
            }
            for tk in tickets(in: page) where !r.entities.contains(where: { $0.kind == .ticket }) { add(DayEntity(kind: .ticket, name: tk, rel: "about", weight: 1.2)) }

        case .editor:
            // "HoloMood.swift — morgan" · "morgan – HoloMood.swift" · "ABC-100.yml — example-org" · "file.ts - project - Cursor"
            var t = rawTitle
            for suf in [" - Cursor", " — Cursor", " - Visual Studio Code", " — Visual Studio Code", " - Zed", " — Zed", " - Windsurf"] { if t.hasSuffix(suf) { t = String(t.dropLast(suf.count)) } }
            t = replacing(#"^●\s*"#, in: t, with: "")
            let parts = t.components(separatedBy: CharacterSet(charactersIn: "—–")).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            let files = matches(#"([\w.-]+\.(?:\#(fileExts.joined(separator: "|"))))\b"#, in: t).map { $0[1] }
            let proj = parts.first(where: { p in !files.contains(where: { p.hasSuffix($0) }) && looksLikeFolder(p) }) ?? parts.first(where: { !$0.contains(".") && $0.count < 40 }) ?? ""
            if !proj.isEmpty { setProject(proj, weight: 2) }
            for f in files.prefix(2) { add(DayEntity(kind: .file, name: f, rel: "about", weight: 1.2, meta: ["ext": String(f.split(separator: ".").last ?? "")])); evidence("file: " + f) }
            for tk in tickets(in: t) { add(DayEntity(kind: .ticket, name: tk, rel: "about", weight: 1.5)) }
            r.cleanTitle = proj.isEmpty ? "editor:\(t.lowercased().prefix(60))" : "editor:\(proj.lowercased())"
            r.label = proj.isEmpty ? ((files.first ?? t).isEmpty ? app : "\(app) · \(files.first ?? t)") : "\(app) · \(proj)" + (files.first.map { " · \($0)" } ?? "")
            let lower = t.lowercased()
            if hasErrors(lines) { r.intent = .debugging; r.confidence = 0.65 }
            else if lower.contains("test") || lower.contains("spec.") { r.intent = .building; r.confidence = 0.55 }
            else if lower.contains("(working tree)") || lower.contains("diff") || lower.contains("review") { r.intent = .reviewing; r.confidence = 0.7 }
            else if files.first.map({ $0.hasSuffix(".md") || $0.hasSuffix(".txt") }) == true { r.intent = .writing; r.confidence = 0.6 }
            else { r.intent = .coding; r.confidence = 0.7 }
            for p in typedClean.prefix(4) { evidence("typed: " + p.replacingOccurrences(of: "\n", with: " ").prefix(120)) }

        case .claudeApp:
            r.entities[0] = DayEntity(kind: .tool, name: "Claude", rel: "uses", weight: 0.5)
            let conv = rawTitle == "Claude" || rawTitle.isEmpty ? "" : rawTitle.replacingOccurrences(of: " - Claude", with: "")
            r.cleanTitle = conv.isEmpty ? "claude-app" : "claude-app:\(conv.lowercased().prefix(60))"; r.label = conv.isEmpty ? "Claude" : "Claude · \(conv)"
            r.intent = .assisting; r.confidence = 0.8
            if !conv.isEmpty { add(DayEntity(kind: .topic, name: conv, rel: "about", weight: 1.2)) }
            for p in typedClean {
                evidence("prompt: " + p.replacingOccurrences(of: "\n", with: " "))
                for repo in repos(in: p) { add(DayEntity(kind: .repo, name: repo, rel: "about", weight: 1.5)); if r.project.isEmpty { setProject(String(repo.split(separator: "/").last ?? ""), weight: 1) } }
                for t in tickets(in: p) { add(DayEntity(kind: .ticket, name: t, rel: "about", weight: 1.3)) }
                for e in mentions(in: p) { add(e) }
                for kp in knownProjects where p.lowercased().contains(" \(kp) ") || p.lowercased().contains(" \(kp)'") || p.lowercased().hasPrefix("\(kp) ") { if r.project.isEmpty { setProject(kp, weight: 1) } }
            }

        case .notes, .design, .mail, .calendar, .dashboard, .other, .claudeCode:
            var t = rawTitle
            for suf in [" – Figma", " - Figma", " - Notion", " — Notion", " - Obsidian", " — Pages", " - TextEdit"] { if t.hasSuffix(suf) { t = String(t.dropLast(suf.count)) } }
            t = t.trimmingCharacters(in: .whitespaces)
            switch fam {
            case .design: r.intent = .designing; r.confidence = 0.8
            case .notes: r.intent = .writing; r.confidence = 0.7
            case .mail: r.intent = .communicating; r.confidence = 0.8
            case .calendar: r.intent = .planning; r.confidence = 0.7
            default: r.intent = .browsing; r.confidence = 0.3
            }
            if !t.isEmpty, !t.lowercased().hasPrefix("untitled"), fam == .notes || fam == .design { add(DayEntity(kind: .doc, name: String(t.prefix(80)), rel: "about", weight: 1.5, meta: ["app": app])) }
            r.cleanTitle = "\(fam.rawValue):\(t.lowercased().prefix(60))"; r.label = t.isEmpty ? app : "\(app) · \(t.prefix(50))"
            for p in typedClean.prefix(6) { evidence("typed: " + p.replacingOccurrences(of: "\n", with: " ").prefix(140)); for e in mentions(in: p) { add(e) } }
            for tk in tickets(in: (t + "\n" + typedClean.joined(separator: "\n"))) { add(DayEntity(kind: .ticket, name: tk, rel: "about", weight: 1.2)) }
        }
        // tickets belong to the project the activity is in; people in channels; searches to their site
        if !r.project.isEmpty, let proj = r.entities.first(where: { $0.kind == .project }) {
            for e in r.entities where [.ticket, .file, .pr].contains(e.kind) && !r.links.contains(where: { $0.a == e }) { link(e, proj, "in") }
        }
        r.evidence = Array(r.evidence.prefix(12))
        return r
    }

    /// Do two readings describe the same activity? Same app and the same identity (channel, page, project…).
    static func sameActivity(_ a: Reading, _ b: Reading) -> Bool {
        a.app == b.app && a.cleanTitle == b.cleanTitle
    }
}
