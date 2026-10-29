import Foundation
import Combine

struct Fact: Codable, Identifiable, Hashable {
    var id = UUID()
    var text: String
    var createdAt = Date()
}

struct Reminder: Codable, Identifiable, Hashable {
    var id = UUID()
    var text: String
    var fireAt: Date
    var createdAt = Date()
    var recur: String? = nil            // nil = one-shot; "daily" | "weekday" | "weekly" | "dow:N" | "hours:N"
    var source: String? = nil           // nil = you asked; "message" = picked up from something you sent
    var context: String? = nil          // "You told Beta Two in Slack at 12:40: “I'll share the PR by 3”"

    /// Human phrase for the recurrence, e.g. "every weekday".
    var recurLabel: String? {
        guard let r = recur else { return nil }
        if r == "daily" { return "every day" }
        if r == "weekday" { return "every weekday" }
        if r == "weekly" { return "every week" }
        if r.hasPrefix("hours:"), let n = Int(r.dropFirst(6)) { return n == 1 ? "every hour" : "every \(n) hours" }
        if r.hasPrefix("dow:"), let n = Int(r.dropFirst(4)) {
            let days = ["", "every Sunday", "every Monday", "every Tuesday", "every Wednesday", "every Thursday", "every Friday", "every Saturday"]
            return (1...7).contains(n) ? days[n] : "weekly"
        }
        return "repeating"
    }
}

struct Todo: Codable, Identifiable, Hashable {
    var id = UUID()
    var text: String
    var done = false
    var createdAt = Date()
    var doneAt: Date? = nil
}

struct Note: Codable, Identifiable, Hashable {
    var id = UUID()
    var text: String
    var createdAt = Date()
}

struct ChatTurn: Codable, Hashable {
    var role: String   // "user" | "assistant"
    var content: String
}

/// One full exchange, kept for the history panel (independent of the short LLM context window).
struct ChatEntry: Codable, Identifiable, Hashable {
    var id = UUID()
    var user: String
    var assistant: String
    var date = Date()
}

struct MemoryData: Codable {
    var facts: [Fact] = []
    var reminders: [Reminder] = []
    var lastFired: [String: Date] = [:]
    var history: [ChatTurn] = []
    var stats: [String: Int] = [:]
    var firstLaunch: Date = Date()
    var seenNews: [String] = []
    var newsCache: [NewsItem] = []
    var lastNewsFetch: Date? = nil
    var lastNewsURL: String? = nil
    var chatLog: [ChatEntry] = []
    var focusLog: [Date] = []          // end time of every completed focus block
    var todos: [Todo] = []
    var notes: [Note] = []
    var lastBriefDay: Date? = nil      // last morning-brief date (one per calendar day)
    var seenPRs: [String] = []         // (legacy, unused)
    var prStatus: [String: String] = [:]   // your PR url -> last seen status label

    init() {}

    /// Tolerant decoding so new fields never break an older memory.json.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        facts = try c.decodeIfPresent([Fact].self, forKey: .facts) ?? []
        reminders = try c.decodeIfPresent([Reminder].self, forKey: .reminders) ?? []
        lastFired = try c.decodeIfPresent([String: Date].self, forKey: .lastFired) ?? [:]
        history = try c.decodeIfPresent([ChatTurn].self, forKey: .history) ?? []
        stats = try c.decodeIfPresent([String: Int].self, forKey: .stats) ?? [:]
        firstLaunch = try c.decodeIfPresent(Date.self, forKey: .firstLaunch) ?? Date()
        seenNews = try c.decodeIfPresent([String].self, forKey: .seenNews) ?? []
        newsCache = try c.decodeIfPresent([NewsItem].self, forKey: .newsCache) ?? []
        lastNewsFetch = try c.decodeIfPresent(Date.self, forKey: .lastNewsFetch)
        lastNewsURL = try c.decodeIfPresent(String.self, forKey: .lastNewsURL)
        chatLog = try c.decodeIfPresent([ChatEntry].self, forKey: .chatLog) ?? []
        focusLog = try c.decodeIfPresent([Date].self, forKey: .focusLog) ?? []
        todos = try c.decodeIfPresent([Todo].self, forKey: .todos) ?? []
        notes = try c.decodeIfPresent([Note].self, forKey: .notes) ?? []
        lastBriefDay = try c.decodeIfPresent(Date.self, forKey: .lastBriefDay)
        seenPRs = try c.decodeIfPresent([String].self, forKey: .seenPRs) ?? []
        prStatus = try c.decodeIfPresent([String: String].self, forKey: .prStatus) ?? [:]
    }
}

final class MemoryStore: ObservableObject {
    static let shared = MemoryStore()
    static let file = Settings.dir.appendingPathComponent("memory.json")

    @Published var data: MemoryData {
        didSet { save() }
    }

    private init() {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        if let raw = try? Data(contentsOf: MemoryStore.file),
           let d = try? dec.decode(MemoryData.self, from: raw) {
            data = d
        } else {
            data = MemoryData()
        }
    }

    private func save() {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        if let d = try? enc.encode(data) { try? d.write(to: MemoryStore.file, options: .atomic) }
    }

    // MARK: Facts
    @discardableResult
    func remember(_ text: String) -> Fact {
        let f = Fact(text: text.trimmingCharacters(in: .whitespacesAndNewlines))
        data.facts.append(f)
        bump("facts")
        return f
    }

    func forget(matching query: String) -> Int {
        let q = query.lowercased()
        let before = data.facts.count
        data.facts.removeAll { $0.text.lowercased().contains(q) }
        return before - data.facts.count
    }

    func forget(id: UUID) { data.facts.removeAll { $0.id == id } }
    func forgetAll() { data.facts.removeAll() }

    // MARK: Reminders
    @discardableResult
    func addReminder(_ text: String, at date: Date, recur: String? = nil, source: String? = nil, context: String? = nil) -> Reminder {
        let r = Reminder(text: text.trimmingCharacters(in: .whitespacesAndNewlines), fireAt: date, recur: recur, source: source, context: context)
        data.reminders.append(r)
        data.reminders.sort { $0.fireAt < $1.fireAt }
        bump("reminders")
        return r
    }

    func removeReminder(id: UUID) { data.reminders.removeAll { $0.id == id } }

    func removeReminders(matching query: String) -> Int {
        let q = query.lowercased()
        let before = data.reminders.count
        data.reminders.removeAll { $0.text.lowercased().contains(q) }
        return before - data.reminders.count
    }

    func popDueReminders(now: Date = Date()) -> [Reminder] {
        var fired: [Reminder] = [], kept: [Reminder] = []
        for r in data.reminders {
            if r.fireAt <= now {
                fired.append(r)
                if let rule = r.recur {                                   // recurring: reschedule instead of dropping
                    var nr = r; nr.fireAt = MemoryStore.nextFire(after: r.fireAt, rule: rule, notBefore: now); kept.append(nr)
                }
            } else { kept.append(r) }
        }
        if !fired.isEmpty { data.reminders = kept.sorted { $0.fireAt < $1.fireAt } }
        return fired
    }

    /// Next occurrence strictly after `now`, stepping from `date` by the recurrence rule.
    static func nextFire(after date: Date, rule: String, notBefore now: Date) -> Date {
        let cal = Calendar.current
        func step(_ d: Date) -> Date {
            if rule == "weekly" || rule.hasPrefix("dow:") { return cal.date(byAdding: .day, value: 7, to: d) ?? d.addingTimeInterval(604800) }
            if rule.hasPrefix("hours:"), let n = Int(rule.dropFirst(6)) { return d.addingTimeInterval(Double(n) * 3600) }
            if rule == "weekday" {
                var n = cal.date(byAdding: .day, value: 1, to: d) ?? d
                while [1, 7].contains(cal.component(.weekday, from: n)) { n = cal.date(byAdding: .day, value: 1, to: n) ?? n }
                return n
            }
            return cal.date(byAdding: .day, value: 1, to: d) ?? d.addingTimeInterval(86400)   // daily
        }
        var d = date
        var guardN = 0
        repeat { d = step(d); guardN += 1 } while d <= now && guardN < 100000
        return d
    }

    // MARK: To-dos
    @discardableResult
    func addTodo(_ text: String) -> Todo {
        let t = Todo(text: text.trimmingCharacters(in: .whitespacesAndNewlines))
        data.todos.append(t); bump("todosAdded"); return t
    }
    func toggleTodo(id: UUID) {
        guard let i = data.todos.firstIndex(where: { $0.id == id }) else { return }
        data.todos[i].done.toggle()
        data.todos[i].doneAt = data.todos[i].done ? Date() : nil
        if data.todos[i].done { bump("todosDone") }
    }
    /// Mark the best fuzzy match done; returns the todo text, or nil if nothing matched.
    func completeTodo(matching q: String) -> String? {
        let needle = q.lowercased().trimmingCharacters(in: .whitespaces)
        let open = data.todos.enumerated().filter { !$0.element.done }
        guard let hit = open.first(where: { $0.element.text.lowercased() == needle })
            ?? open.first(where: { $0.element.text.lowercased().contains(needle) }) else { return nil }
        data.todos[hit.offset].done = true; data.todos[hit.offset].doneAt = Date(); bump("todosDone")
        return hit.element.text
    }
    func removeTodo(id: UUID) { data.todos.removeAll { $0.id == id } }
    func clearDoneTodos() { data.todos.removeAll { $0.done } }
    var openTodos: [Todo] { data.todos.filter { !$0.done } }

    // MARK: Notes (also appended to inbox.md)
    @discardableResult
    func addNote(_ text: String) -> Note {
        let n = Note(text: text.trimmingCharacters(in: .whitespacesAndNewlines))
        data.notes.append(n); bump("notes")
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH:mm"
        let line = "- \(f.string(from: n.createdAt))  \(n.text)\n"
        let url = Settings.dir.appendingPathComponent("inbox.md")
        if let h = try? FileHandle(forWritingTo: url) { h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close() }
        else { try? Data(("# Morgan inbox\n\n" + line).utf8).write(to: url) }
        return n
    }

    // MARK: Interval timers
    func lastFired(_ key: String) -> Date? { data.lastFired[key] }
    func markFired(_ key: String, at date: Date = Date()) { data.lastFired[key] = date }

    // MARK: Chat history
    func appendHistory(user: String, assistant: String, cap: Int) {
        data.history.append(ChatTurn(role: "user", content: user))
        data.history.append(ChatTurn(role: "assistant", content: assistant))
        let keep = max(0, cap * 2)
        if data.history.count > keep { data.history.removeFirst(data.history.count - keep) }
        bump("chats")
    }
    func clearHistory() { data.history.removeAll() }

    // MARK: Chat log (history panel)
    func logChat(user: String, assistant: String) {
        let u = user.trimmingCharacters(in: .whitespacesAndNewlines), a = assistant.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !u.isEmpty, !a.isEmpty else { return }
        data.chatLog.append(ChatEntry(user: u, assistant: a))
        if data.chatLog.count > 2000 { data.chatLog.removeFirst(data.chatLog.count - 2000) }
    }
    func clearChatLog() { data.chatLog.removeAll() }
    func searchChat(_ q: String) -> [ChatEntry] {
        let needle = q.trimmingCharacters(in: .whitespaces).lowercased()
        let all = data.chatLog.reversed()
        if needle.isEmpty { return Array(all) }
        return all.filter { $0.user.lowercased().contains(needle) || $0.assistant.lowercased().contains(needle) }
    }

    func markPRSeen(_ id: String) {
        if !data.seenPRs.contains(id) { data.seenPRs.append(id) }
        if data.seenPRs.count > 400 { data.seenPRs.removeFirst(data.seenPRs.count - 400) }
    }

    func bump(_ key: String) { data.stats[key, default: 0] += 1 }

    // MARK: Focus log
    func logFocus(minutes: Int) {
        data.focusLog.append(Date())
        if data.focusLog.count > 2000 { data.focusLog.removeFirst(data.focusLog.count - 2000) }
        data.stats["focusMinutes", default: 0] += minutes
        bump("focusSessions")
    }
    var focusSessionsToday: Int { data.focusLog.filter { Calendar.current.isDateInToday($0) }.count }
    /// Consecutive days (ending today) with at least one completed block.
    var focusStreakDays: Int {
        let cal = Calendar.current
        var n = 0, day = Date()
        while data.focusLog.contains(where: { cal.isDate($0, inSameDayAs: day) }) {
            n += 1
            guard let prev = cal.date(byAdding: .day, value: -1, to: day) else { break }
            day = prev
        }
        return n
    }

    // MARK: News
    func storeNews(_ items: [NewsItem]) {
        data.newsCache = Array(items.prefix(60))                                   // the panel shows a page, not the whole feed
        data.lastNewsFetch = Date()
    }
    /// Caches that would otherwise grow with the weeks: the news feed and the seen list (the nightly pass calls this).
    func trimCaches() {
        if data.newsCache.count > 60 { data.newsCache = Array(data.newsCache.prefix(60)) }
        if data.seenNews.count > 400 { data.seenNews.removeFirst(data.seenNews.count - 400) }
        if data.chatLog.count > 200 { data.chatLog.removeFirst(data.chatLog.count - 200) }
    }
    func markNewsSeen(_ id: String) {
        data.seenNews.append(id)
        if data.seenNews.count > 600 { data.seenNews.removeFirst(data.seenNews.count - 600) }
    }
    var unseenNews: [NewsItem] {
        let seen = Set(data.seenNews)
        return data.newsCache.filter { !seen.contains($0.id) }
    }
}
