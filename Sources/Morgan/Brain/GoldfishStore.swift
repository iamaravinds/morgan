import Foundation
import SQLite3
import NaturalLanguage

/// What the day map keeps: activity spans (one stretch of doing one thing in one app) with what they were about, a
/// guessed intent, a summary, evidence lines (commands, prompts, searches, file names: short and already redacted),
/// an embedding, the 30-second samples that made them (app and window title only), what you typed and copied, the
/// entities each activity touched (with the relation), relations between entities, and the goals the LLM threads the
/// day into. Screen text itself is never written anywhere.
struct GoldfishSpan: Identifiable {
    var id: Int64
    var start: Double            // unix seconds
    var end: Double
    var app: String
    var title: String            // last raw window title
    var cleanTitle: String       // the activity's identity (see DayMapParser)
    var label: String            // "Claude Code · morgan"
    var summary: String
    var intent: String
    var project: String
    var confidence: Double
    var tags: [String]
    var keywords: [String]
    var evidence: [String]
    var vector: [Float]
    var samples: Int
    var goalID: Int64
    var why: String              // the purpose or request behind it, when known
    var actions: [(entity: String, action: String)]   // what was done to or with each entity ("Alpha One" → "asked about the sample item")
    var actionsAsked = false     // the everyday model has been asked for the actions (an empty answer is an answer)
    var minutes: Double { max(0.5, (end - start) / 60) }
    /// What to call this stretch: the model's summary, else the reader's label without a dangling separator.
    var shown: String { DayMapParser.tidyLabel(summary.isEmpty ? label : summary) }
    /// The action on one entity, by name (any spelling), if the models named it.
    func action(on name: String) -> String? { actions.first { DayMapParser.sameName($0.entity, name) || $0.entity.lowercased() == name.lowercased() }?.action }
    var intentValue: Intent { Intent(rawValue: intent) ?? .unknown }
    var llmTouched: Bool { !tags.isEmpty }
}

struct GoldfishGoal: Identifiable {
    var id: Int64
    var day: String
    var title: String
    var intent: String
    var project: String
    var summary: String
    var steps: [String]
    var spanIDs: [Int64]
    var people: [String]
    var contexts: [String: String] = [:]      // person → what you and they were about, and why
}

/// What the models infer you still have to do, are working towards, or must not miss; plus what you told Morgan directly.
struct AgendaItem: Identifiable {
    var id: Int64
    var kind: String          // todo | goal | reminder
    var title: String
    var detail: String        // the why, the summary, the next step
    var status: String        // todo: open | stale | done · goal: active | blocked | paused | done · reminder: pending
    var due: Double           // unix seconds, 0 when none
    var source: String        // "goal:12,activity:34" · "typed" · "you"
    var since: String         // yyyy-MM-dd first seen
    var entity: String        // the person, ticket, project… the item is about, when the models named one
    var done: Bool
    var dismissed: Bool
    var updated: Double
}

struct EntityRow {
    var id: Int64
    var kind: NodeKind
    var name: String
    var meta: [String: String]
    var links: [(span: Int64, weight: Double, rel: String)]
}

/// SQLite at ~/Library/Application Support/Morgan/daymap.sqlite. Every call runs on one serial queue, so the store
/// is safe from the heartbeat, the summariser and the dashboard's server thread at once.
final class GoldfishStore {
    static let file = Settings.dir.appendingPathComponent("daymap.sqlite")
    private var db: OpaquePointer?
    private let q = DispatchQueue(label: "com.aravind.morgan.goldfish")
    private let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
    /// The vector engine attached to this connection (false = blobs only, no nearest-neighbour queries).
    private(set) var vecOK = false

    init?(path: String = GoldfishStore.file.path, readOnly: Bool = false) {
        var handle: OpaquePointer?
        let flags = readOnly ? SQLITE_OPEN_READONLY : (SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE)
        guard sqlite3_open_v2(path, &handle, flags | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK, let handle else { return nil }
        db = handle
        vecOK = VectorDB.attach(handle)
        if !readOnly {
            exec("""
            PRAGMA journal_mode=WAL;
            CREATE TABLE IF NOT EXISTS spans(id INTEGER PRIMARY KEY, start REAL, end REAL, app TEXT, title TEXT, summary TEXT, tags TEXT, keywords TEXT, vec BLOB, samples INTEGER DEFAULT 0);
            CREATE TABLE IF NOT EXISTS samples(id INTEGER PRIMARY KEY, ts REAL, app TEXT, title TEXT, span_id INTEGER);
            CREATE INDEX IF NOT EXISTS spans_start ON spans(start);
            CREATE INDEX IF NOT EXISTS samples_ts ON samples(ts);
            CREATE TABLE IF NOT EXISTS entities(id INTEGER PRIMARY KEY, kind TEXT, name TEXT, UNIQUE(kind, name));
            CREATE TABLE IF NOT EXISTS span_entities(span_id INTEGER, entity_id INTEGER, weight REAL DEFAULT 1, PRIMARY KEY(span_id, entity_id));
            CREATE INDEX IF NOT EXISTS span_entities_e ON span_entities(entity_id);
            CREATE TABLE IF NOT EXISTS inputs(id INTEGER PRIMARY KEY, ts REAL, app TEXT, window TEXT, field TEXT, url TEXT, text TEXT, span_id INTEGER DEFAULT 0);
            CREATE INDEX IF NOT EXISTS inputs_ts ON inputs(ts);
            CREATE TABLE IF NOT EXISTS entity_links(a INTEGER, b INTEGER, rel TEXT, weight REAL DEFAULT 1, PRIMARY KEY(a, b, rel));
            CREATE TABLE IF NOT EXISTS goals(id INTEGER PRIMARY KEY, day TEXT, title TEXT, intent TEXT, project TEXT, summary TEXT, steps TEXT, span_ids TEXT, people TEXT, created REAL);
            CREATE INDEX IF NOT EXISTS goals_day ON goals(day);
            CREATE TABLE IF NOT EXISTS day_meta(day TEXT PRIMARY KEY, narrative TEXT, sig TEXT, thought_at REAL, model TEXT);
            CREATE TABLE IF NOT EXISTS agenda(id INTEGER PRIMARY KEY, kind TEXT, title TEXT, detail TEXT, status TEXT, due REAL DEFAULT 0, source TEXT, since TEXT, done INTEGER DEFAULT 0, dismissed INTEGER DEFAULT 0, updated REAL);
            CREATE TABLE IF NOT EXISTS agenda_meta(key TEXT PRIMARY KEY, value TEXT);
            """)
            // 2026-10-01: the map learned what things are
            for (col, decl) in [("clean_title", "TEXT DEFAULT ''"), ("label", "TEXT DEFAULT ''"), ("intent", "TEXT DEFAULT ''"), ("project", "TEXT DEFAULT ''"),
                                ("evidence", "TEXT DEFAULT ''"), ("goal_id", "INTEGER DEFAULT 0"), ("confidence", "REAL DEFAULT 0"), ("why", "TEXT DEFAULT ''"), ("actions", "TEXT DEFAULT ''")] { addColumn("spans", col, decl) }
            addColumn("goals", "contexts", "TEXT DEFAULT ''")
            addColumn("agenda", "entity", "TEXT DEFAULT ''")
            addColumn("entities", "meta", "TEXT DEFAULT ''")
            addColumn("span_entities", "rel", "TEXT DEFAULT 'about'")
            exec("UPDATE entities SET kind = 'tool' WHERE kind = 'app'")
            if vecOK {
                exec("CREATE VIRTUAL TABLE IF NOT EXISTS span_vec USING vec0(span_id INTEGER PRIMARY KEY, embedding float[\(VectorDB.dimension)])")
                exec("CREATE VIRTUAL TABLE IF NOT EXISTS entity_vec USING vec0(entity_id INTEGER PRIMARY KEY, embedding float[\(VectorDB.dimension)])")
                exec("CREATE VIRTUAL TABLE IF NOT EXISTS input_vec USING vec0(input_id INTEGER PRIMARY KEY, embedding float[\(VectorDB.dimension)])")
            }
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path)
        }
    }
    deinit { if let db { sqlite3_close(db) } }

    private func exec(_ sql: String) { q.sync { _ = sqlite3_exec(db, sql, nil, nil, nil) } }
    private func bind(_ s: OpaquePointer?, _ i: Int32, _ v: String) { sqlite3_bind_text(s, i, v, -1, transient) }
    private func column(_ s: OpaquePointer?, _ i: Int32) -> String { sqlite3_column_text(s, i).map { String(cString: $0) } ?? "" }
    /// Finalize and forget: a finalized statement must never be finalized again (prepare only resets the pointer when it runs).
    private func fin(_ s: inout OpaquePointer?) { sqlite3_finalize(s); s = nil }
    private func addColumn(_ table: String, _ col: String, _ decl: String) {
        q.sync {
            var s: OpaquePointer?
            var have = false
            if sqlite3_prepare_v2(db, "PRAGMA table_info(\(table))", -1, &s, nil) == SQLITE_OK {
                while sqlite3_step(s) == SQLITE_ROW { if column(s, 1) == col { have = true } }
            }
            fin(&s)
            if !have { sqlite3_exec(db, "ALTER TABLE \(table) ADD COLUMN \(col) \(decl)", nil, nil, nil) }
        }
    }
    static func jsonList(_ a: [String]) -> String { String(data: (try? JSONSerialization.data(withJSONObject: a)) ?? Data("[]".utf8), encoding: .utf8) ?? "[]" }
    static func listJSON(_ s: String) -> [String] { (try? JSONSerialization.jsonObject(with: Data(s.utf8))) as? [String] ?? [] }
    static func metaJSON(_ m: [String: String]) -> String { m.isEmpty ? "" : (String(data: (try? JSONSerialization.data(withJSONObject: m)) ?? Data(), encoding: .utf8) ?? "") }
    static func jsonMeta(_ s: String) -> [String: String] { s.isEmpty ? [:] : ((try? JSONSerialization.jsonObject(with: Data(s.utf8))) as? [String: String] ?? [:]) }

    // MARK: writes

    func addSample(ts: Double, app: String, title: String, spanID: Int64) {
        q.sync {
            var s: OpaquePointer?
            guard sqlite3_prepare_v2(db, "INSERT INTO samples(ts, app, title, span_id) VALUES(?,?,?,?)", -1, &s, nil) == SQLITE_OK else { return }
            sqlite3_bind_double(s, 1, ts); bind(s, 2, app); bind(s, 3, title); sqlite3_bind_int64(s, 4, spanID)
            sqlite3_step(s); fin(&s)
        }
    }

    /// A new activity from a reading of its first window.
    func openSpan(start: Double, title: String, reading r: Reading) -> Int64 {
        q.sync {
            var s: OpaquePointer?
            guard sqlite3_prepare_v2(db, "INSERT INTO spans(start, end, app, title, summary, tags, keywords, samples, clean_title, label, intent, project, confidence, evidence) VALUES(?,?,?,?,?,'','',1,?,?,?,?,?,?)", -1, &s, nil) == SQLITE_OK else { return 0 }
            sqlite3_bind_double(s, 1, start); sqlite3_bind_double(s, 2, start); bind(s, 3, r.app); bind(s, 4, title); bind(s, 5, r.label)
            bind(s, 6, r.cleanTitle); bind(s, 7, r.label); bind(s, 8, r.intent.rawValue); bind(s, 9, r.project); sqlite3_bind_double(s, 10, r.confidence); bind(s, 11, GoldfishStore.jsonList(r.evidence))
            sqlite3_step(s); fin(&s)
            return sqlite3_last_insert_rowid(db)
        }
    }

    func updateSpan(_ id: Int64, end: Double? = nil, title: String? = nil, cleanTitle: String? = nil, label: String? = nil, summary: String? = nil, intent: String? = nil, project: String? = nil,
                    confidence: Double? = nil, tags: [String]? = nil, keywords: [String]? = nil, evidence: [String]? = nil, vector: [Float]? = nil, samples: Int? = nil, goalID: Int64? = nil, why: String? = nil,
                    actions: [(entity: String, action: String)]? = nil) {
        q.sync {
            var sets: [String] = []
            var binders: [(OpaquePointer?, Int32) -> Void] = []
            func set(_ col: String, _ b: @escaping (OpaquePointer?, Int32) -> Void) { sets.append("\(col) = ?"); binders.append(b) }
            if let end { set("end") { sqlite3_bind_double($0, $1, end) } }
            if let title { set("title") { [self] in bind($0, $1, title) } }
            if let cleanTitle { set("clean_title") { [self] in bind($0, $1, cleanTitle) } }
            if let label { set("label") { [self] in bind($0, $1, label) } }
            if let summary { set("summary") { [self] in bind($0, $1, summary) } }
            if let intent { set("intent") { [self] in bind($0, $1, intent) } }
            if let project { set("project") { [self] in bind($0, $1, project) } }
            if let confidence { set("confidence") { sqlite3_bind_double($0, $1, confidence) } }
            if let tags { set("tags") { [self] in bind($0, $1, tags.joined(separator: ",")) } }
            if let keywords { set("keywords") { [self] in bind($0, $1, keywords.joined(separator: ",")) } }
            if let evidence { set("evidence") { [self] in bind($0, $1, GoldfishStore.jsonList(evidence)) } }
            if let vector { set("vec") { [self] st, idx in if vecOK { _ = sqlite3_bind_null(st, idx) } else { vector.withUnsafeBufferPointer { buf in _ = sqlite3_bind_blob(st, idx, buf.baseAddress, Int32(buf.count * 4), transient) } } } }   // the vector table holds it; the blob is only for a build without one
            if let samples { set("samples") { sqlite3_bind_int($0, $1, Int32(samples)) } }
            if let goalID { set("goal_id") { sqlite3_bind_int64($0, $1, goalID) } }
            if let why { set("why") { [self] in bind($0, $1, why) } }
            if let actions { set("actions") { [self] in let j = GoldfishStore.metaJSON(Dictionary(actions.map { ($0.entity, $0.action) }, uniquingKeysWith: { a, _ in a })); bind($0, $1, j.isEmpty ? "{}" : j) } }   // "{}": asked, nothing named
            guard !sets.isEmpty else { return }
            var s: OpaquePointer?
            guard sqlite3_prepare_v2(db, "UPDATE spans SET \(sets.joined(separator: ", ")) WHERE id = ?", -1, &s, nil) == SQLITE_OK else { return }
            for (i, b) in binders.enumerated() { b(s, Int32(i + 1)) }
            sqlite3_bind_int64(s, Int32(binders.count + 1), id)
            sqlite3_step(s); fin(&s)
        }
    }

    // MARK: vectors and entities

    private func bindVec(_ s: OpaquePointer?, _ i: Int32, _ v: [Float]) {
        VectorDB.fit(v).withUnsafeBufferPointer { buf in _ = sqlite3_bind_blob(s, i, buf.baseAddress, Int32(buf.count * 4), transient) }
    }
    /// The span's embedding into the vector table (replace).
    func setVector(span id: Int64, _ v: [Float]) {
        guard vecOK, !v.isEmpty else { return }
        q.sync {
            var s: OpaquePointer?
            if sqlite3_prepare_v2(db, "DELETE FROM span_vec WHERE span_id = ?", -1, &s, nil) == SQLITE_OK { sqlite3_bind_int64(s, 1, id); sqlite3_step(s) }; fin(&s)
            guard sqlite3_prepare_v2(db, "INSERT INTO span_vec(span_id, embedding) VALUES(?, ?)", -1, &s, nil) == SQLITE_OK else { return }
            sqlite3_bind_int64(s, 1, id); bindVec(s, 2, v); sqlite3_step(s); fin(&s)
        }
    }
    /// Nearest spans to a vector: (span id, distance), closest first.
    func nearestSpans(_ v: [Float], k: Int) -> [(Int64, Double)] {
        guard vecOK else { return [] }
        return q.sync {
            var out: [(Int64, Double)] = []
            var s: OpaquePointer?
            guard sqlite3_prepare_v2(db, "SELECT span_id, distance FROM span_vec WHERE embedding MATCH ? AND k = ? ORDER BY distance", -1, &s, nil) == SQLITE_OK else { return [] }
            bindVec(s, 1, v); sqlite3_bind_int(s, 2, Int32(max(1, k)))
            while sqlite3_step(s) == SQLITE_ROW { out.append((sqlite3_column_int64(s, 0), sqlite3_column_double(s, 1))) }
            fin(&s); return out
        }
    }
    /// One row per (kind, name); its embedding is written the first time it is seen; meta keys are merged in. People are
    /// matched by name across spellings (a handle, a first name, a full name), and the fuller spelling wins the label.
    func entityID(_ e: DayEntity) -> Int64 {
        q.sync {
            var s: OpaquePointer?
            var id: Int64 = 0
            var meta: [String: String] = [:]
            if sqlite3_prepare_v2(db, "SELECT id, meta FROM entities WHERE kind = ? AND name = ? COLLATE NOCASE", -1, &s, nil) == SQLITE_OK {
                bind(s, 1, e.kind.rawValue); bind(s, 2, e.name)
                if sqlite3_step(s) == SQLITE_ROW { id = sqlite3_column_int64(s, 0); meta = GoldfishStore.jsonMeta(column(s, 1)) }
            }
            fin(&s)
            if id == 0, e.kind == .person, sqlite3_prepare_v2(db, "SELECT id, name, meta FROM entities WHERE kind = 'person'", -1, &s, nil) == SQLITE_OK {
                var rename: String? = nil
                while sqlite3_step(s) == SQLITE_ROW {
                    let existing = column(s, 1)
                    if DayMapParser.sameName(existing, e.name) {
                        id = sqlite3_column_int64(s, 0); meta = GoldfishStore.jsonMeta(column(s, 2))
                        if e.name.contains(" ") && !existing.contains(" ") || (e.name.contains(" ") == existing.contains(" ") && e.name.count > existing.count) { rename = e.name }
                        break
                    }
                }
                fin(&s)
                if let rename, sqlite3_prepare_v2(db, "UPDATE entities SET name = ? WHERE id = ?", -1, &s, nil) == SQLITE_OK { bind(s, 1, rename); sqlite3_bind_int64(s, 2, id); sqlite3_step(s) }
                fin(&s)
            }
            fin(&s)
            if id == 0 {
                guard sqlite3_prepare_v2(db, "INSERT INTO entities(kind, name, meta) VALUES(?, ?, ?)", -1, &s, nil) == SQLITE_OK else { return 0 }
                bind(s, 1, e.kind.rawValue); bind(s, 2, e.name); bind(s, 3, GoldfishStore.metaJSON(e.meta)); sqlite3_step(s); fin(&s)
                id = sqlite3_last_insert_rowid(db)
                if vecOK, sqlite3_prepare_v2(db, "INSERT INTO entity_vec(entity_id, embedding) VALUES(?, ?)", -1, &s, nil) == SQLITE_OK {
                    sqlite3_bind_int64(s, 1, id); bindVec(s, 2, GoldfishText.embed("\(e.kind.label) \(e.name)")); sqlite3_step(s)
                }
                fin(&s)
            } else if !e.meta.isEmpty {
                var changed = false
                for (k, v) in e.meta where !v.isEmpty && (meta[k] ?? "").isEmpty { meta[k] = v; changed = true }
                if changed, sqlite3_prepare_v2(db, "UPDATE entities SET meta = ? WHERE id = ?", -1, &s, nil) == SQLITE_OK { bind(s, 1, GoldfishStore.metaJSON(meta)); sqlite3_bind_int64(s, 2, id); sqlite3_step(s) }
                fin(&s)
            }
            return id
        }
    }
    func link(span: Int64, entity: Int64, weight: Double, rel: String = "about") {
        guard entity != 0 else { return }
        q.sync {
            var s: OpaquePointer?
            guard sqlite3_prepare_v2(db, "INSERT INTO span_entities(span_id, entity_id, weight, rel) VALUES(?,?,?,?) ON CONFLICT(span_id, entity_id) DO UPDATE SET weight = MAX(weight, excluded.weight), rel = CASE WHEN rel = 'mentions' THEN excluded.rel ELSE rel END", -1, &s, nil) == SQLITE_OK else { return }
            sqlite3_bind_int64(s, 1, span); sqlite3_bind_int64(s, 2, entity); sqlite3_bind_double(s, 3, weight); bind(s, 4, rel)
            sqlite3_step(s); fin(&s)
        }
    }
    /// Everything a reading found, attached to a span.
    func record(_ r: Reading, on span: Int64) {
        for e in r.entities { link(span: span, entity: entityID(e), weight: e.weight, rel: e.rel) }
        for l in r.links { linkEntities(l) }
    }
    /// A search typed on an activity replaces any shorter search it extends (the half-typed versions).
    func dropPrefixSearches(span: Int64, of text: String) {
        let l = text.lowercased()
        q.sync {
            var s: OpaquePointer?
            var stale: [Int64] = []
            if sqlite3_prepare_v2(db, "SELECT e.id, e.name FROM entities e JOIN span_entities se ON se.entity_id = e.id WHERE se.span_id = ? AND e.kind = 'search'", -1, &s, nil) == SQLITE_OK {
                sqlite3_bind_int64(s, 1, span)
                while sqlite3_step(s) == SQLITE_ROW { let n = column(s, 1).lowercased(); if n != l, l.hasPrefix(n) || n.count < 4 { stale.append(sqlite3_column_int64(s, 0)) } }
            }
            fin(&s)
            for id in stale {
                if sqlite3_prepare_v2(db, "DELETE FROM span_entities WHERE span_id = ? AND entity_id = ?", -1, &s, nil) == SQLITE_OK { sqlite3_bind_int64(s, 1, span); sqlite3_bind_int64(s, 2, id); sqlite3_step(s) }
                fin(&s)
                if sqlite3_prepare_v2(db, "DELETE FROM entities WHERE id = ? AND id NOT IN (SELECT entity_id FROM span_entities)", -1, &s, nil) == SQLITE_OK { sqlite3_bind_int64(s, 1, id); sqlite3_step(s) }
                fin(&s)
            }
        }
    }
    func linkEntities(_ l: EntityLink) {
        let a = entityID(l.a), b = entityID(l.b)
        guard a != 0, b != 0, a != b else { return }
        q.sync {
            var s: OpaquePointer?
            guard sqlite3_prepare_v2(db, "INSERT INTO entity_links(a, b, rel, weight) VALUES(?,?,?,1) ON CONFLICT(a, b, rel) DO UPDATE SET weight = weight + 1", -1, &s, nil) == SQLITE_OK else { return }
            sqlite3_bind_int64(s, 1, a); sqlite3_bind_int64(s, 2, b); bind(s, 3, l.rel)
            sqlite3_step(s); fin(&s)
        }
    }
    /// Entities linked to any span in a time range, with the spans (weight, relation) they appear in.
    func entityRows(from: Double, to: Double) -> [EntityRow] {
        q.sync {
            var rows: [Int64: EntityRow] = [:]
            var order: [Int64] = []
            var s: OpaquePointer?
            guard sqlite3_prepare_v2(db, """
                SELECT e.id, e.kind, e.name, e.meta, se.span_id, se.weight, se.rel FROM span_entities se JOIN entities e ON e.id = se.entity_id
                JOIN spans sp ON sp.id = se.span_id WHERE sp.end >= ? AND sp.start < ? ORDER BY e.id
                """, -1, &s, nil) == SQLITE_OK else { return [] }
            sqlite3_bind_double(s, 1, from); sqlite3_bind_double(s, 2, to)
            while sqlite3_step(s) == SQLITE_ROW {
                let id = sqlite3_column_int64(s, 0)
                if rows[id] == nil { rows[id] = EntityRow(id: id, kind: NodeKind(rawValue: column(s, 1)) ?? .topic, name: column(s, 2), meta: GoldfishStore.jsonMeta(column(s, 3)), links: []); order.append(id) }
                rows[id]!.links.append((sqlite3_column_int64(s, 4), sqlite3_column_double(s, 5), column(s, 6)))
            }
            fin(&s)
            return order.compactMap { rows[$0] }
        }
    }
    /// Relations between entities, both sides, for a set of entity ids; the far side is included as a row with no span links.
    func entityLinks(among ids: Set<Int64>) -> (links: [(a: Int64, b: Int64, rel: String, weight: Double)], extra: [EntityRow]) {
        guard !ids.isEmpty else { return ([], []) }
        return q.sync {
            var links: [(Int64, Int64, String, Double)] = []
            var extra: [Int64: EntityRow] = [:]
            var s: OpaquePointer?
            let list = ids.map(String.init).joined(separator: ",")
            guard sqlite3_prepare_v2(db, "SELECT l.a, l.b, l.rel, l.weight, ea.kind, ea.name, ea.meta, eb.kind, eb.name, eb.meta FROM entity_links l JOIN entities ea ON ea.id = l.a JOIN entities eb ON eb.id = l.b WHERE l.a IN (\(list)) OR l.b IN (\(list))", -1, &s, nil) == SQLITE_OK else { return ([], []) }
            while sqlite3_step(s) == SQLITE_ROW {
                let a = sqlite3_column_int64(s, 0), b = sqlite3_column_int64(s, 1)
                links.append((a, b, column(s, 2), sqlite3_column_double(s, 3)))
                if !ids.contains(a) { extra[a] = EntityRow(id: a, kind: NodeKind(rawValue: column(s, 4)) ?? .topic, name: column(s, 5), meta: GoldfishStore.jsonMeta(column(s, 6)), links: []) }
                if !ids.contains(b) { extra[b] = EntityRow(id: b, kind: NodeKind(rawValue: column(s, 7)) ?? .topic, name: column(s, 8), meta: GoldfishStore.jsonMeta(column(s, 9)), links: []) }
            }
            fin(&s)
            return (links.map { (a: $0.0, b: $0.1, rel: $0.2, weight: $0.3) }, Array(extra.values))
        }
    }
    /// Project names seen so far (folders, workspaces, repos), lowercased.
    func knownProjects() -> Set<String> {
        q.sync {
            var out = Set<String>()
            var s: OpaquePointer?
            guard sqlite3_prepare_v2(db, "SELECT name FROM entities WHERE kind IN ('project') UNION SELECT DISTINCT project FROM spans WHERE project <> ''", -1, &s, nil) == SQLITE_OK else { return [] }
            while sqlite3_step(s) == SQLITE_ROW { out.insert(column(s, 0).lowercased()) }
            fin(&s)
            return out
        }
    }
    func span(_ id: Int64) -> GoldfishSpan? { spans(matching: "id = \(id)").first }
    private static let spanColumns = "id, start, end, app, title, summary, tags, keywords, vec, samples, clean_title, label, intent, project, confidence, evidence, goal_id, why, actions"
    private func readSpan(_ s: OpaquePointer?) -> GoldfishSpan {
        var vec: [Float] = []
        if let p = sqlite3_column_blob(s, 8) { let n = Int(sqlite3_column_bytes(s, 8)) / 4; vec = Array(UnsafeBufferPointer(start: p.assumingMemoryBound(to: Float.self), count: n)) }
        func list(_ i: Int32) -> [String] { column(s, i).split(separator: ",").map(String.init).filter { !$0.isEmpty } }
        let label = column(s, 11), summary = column(s, 5)
        return GoldfishSpan(id: sqlite3_column_int64(s, 0), start: sqlite3_column_double(s, 1), end: sqlite3_column_double(s, 2), app: column(s, 3), title: column(s, 4),
                            cleanTitle: column(s, 10), label: label.isEmpty ? summary : label, summary: summary, intent: column(s, 12), project: column(s, 13), confidence: sqlite3_column_double(s, 14),
                            tags: list(6), keywords: list(7), evidence: GoldfishStore.listJSON(column(s, 15)), vector: vec, samples: Int(sqlite3_column_int(s, 9)), goalID: sqlite3_column_int64(s, 16), why: column(s, 17),
                            actions: GoldfishStore.jsonMeta(column(s, 18)).map { (entity: $0.key, action: $0.value) }.sorted { $0.entity < $1.entity }, actionsAsked: !column(s, 18).isEmpty)
    }
    private func spans(matching cond: String) -> [GoldfishSpan] {
        q.sync {
            var out: [GoldfishSpan] = []
            var s: OpaquePointer?
            guard sqlite3_prepare_v2(db, "SELECT \(GoldfishStore.spanColumns) FROM spans WHERE \(cond) ORDER BY start", -1, &s, nil) == SQLITE_OK else { return [] }
            while sqlite3_step(s) == SQLITE_ROW { out.append(readSpan(s)) }
            fin(&s); return out
        }
    }

    // MARK: what you typed

    /// Save a typed input; `replacing` a row id updates it (a longer version of the same text), 0 inserts.
    func saveInput(_ i: TypedInput, replacing: Int64, spanID: Int64, vector: [Float]) -> Int64 {
        q.sync {
            var s: OpaquePointer?
            var id = replacing
            if replacing != 0, sqlite3_prepare_v2(db, "UPDATE inputs SET ts = ?, text = ?, window = ?, url = ? WHERE id = ?", -1, &s, nil) == SQLITE_OK {
                sqlite3_bind_double(s, 1, i.ts); bind(s, 2, i.text); bind(s, 3, i.window); bind(s, 4, i.url); sqlite3_bind_int64(s, 5, replacing)
                sqlite3_step(s); fin(&s)
                if sqlite3_changes(db) == 0 { id = 0 }
            }
            if id == 0 {
                guard sqlite3_prepare_v2(db, "INSERT INTO inputs(ts, app, window, field, url, text, span_id) VALUES(?,?,?,?,?,?,?)", -1, &s, nil) == SQLITE_OK else { return 0 }
                sqlite3_bind_double(s, 1, i.ts); bind(s, 2, i.app); bind(s, 3, i.window); bind(s, 4, i.field); bind(s, 5, i.url); bind(s, 6, i.text); sqlite3_bind_int64(s, 7, spanID)
                sqlite3_step(s); fin(&s)
                id = sqlite3_last_insert_rowid(db)
            }
            if vecOK, !vector.isEmpty {
                if sqlite3_prepare_v2(db, "DELETE FROM input_vec WHERE input_id = ?", -1, &s, nil) == SQLITE_OK { sqlite3_bind_int64(s, 1, id); sqlite3_step(s) }; fin(&s)
                if sqlite3_prepare_v2(db, "INSERT INTO input_vec(input_id, embedding) VALUES(?, ?)", -1, &s, nil) == SQLITE_OK { sqlite3_bind_int64(s, 1, id); bindVec(s, 2, vector); sqlite3_step(s) }
                fin(&s)
            }
            return id
        }
    }
    private func readInputs(_ sql: String, _ bindings: (OpaquePointer?) -> Void) -> [(id: Int64, input: TypedInput, spanID: Int64)] {
        q.sync {
            var out: [(Int64, TypedInput, Int64)] = []
            var s: OpaquePointer?
            guard sqlite3_prepare_v2(db, sql, -1, &s, nil) == SQLITE_OK else { return [] }
            bindings(s)
            while sqlite3_step(s) == SQLITE_ROW {
                out.append((sqlite3_column_int64(s, 0), TypedInput(ts: sqlite3_column_double(s, 1), app: column(s, 2), window: column(s, 3), field: column(s, 4), url: column(s, 5), text: column(s, 6)), sqlite3_column_int64(s, 7)))
            }
            fin(&s)
            return out.map { (id: $0.0, input: $0.1, spanID: $0.2) }
        }
    }
    func inputs(from: Double, to: Double, limit: Int = 500) -> [(id: Int64, input: TypedInput, spanID: Int64)] {
        readInputs("SELECT id, ts, app, window, field, url, text, span_id FROM inputs WHERE ts >= ? AND ts < ? ORDER BY ts DESC LIMIT ?") { s in sqlite3_bind_double(s, 1, from); sqlite3_bind_double(s, 2, to); sqlite3_bind_int(s, 3, Int32(limit)) }
    }
    func inputs(forSpan id: Int64) -> [(id: Int64, input: TypedInput, spanID: Int64)] {
        readInputs("SELECT id, ts, app, window, field, url, text, span_id FROM inputs WHERE span_id = ? ORDER BY ts") { s in sqlite3_bind_int64(s, 1, id) }
    }
    func input(_ id: Int64) -> TypedInput? { readInputs("SELECT id, ts, app, window, field, url, text, span_id FROM inputs WHERE id = ?") { s in sqlite3_bind_int64(s, 1, id) }.first?.input }
    /// Nearest typed inputs to a vector.
    func nearestInputs(_ v: [Float], k: Int) -> [(Int64, Double)] {
        guard vecOK else { return [] }
        return q.sync {
            var out: [(Int64, Double)] = []
            var s: OpaquePointer?
            guard sqlite3_prepare_v2(db, "SELECT input_id, distance FROM input_vec WHERE embedding MATCH ? AND k = ? ORDER BY distance", -1, &s, nil) == SQLITE_OK else { return [] }
            bindVec(s, 1, v); sqlite3_bind_int(s, 2, Int32(max(1, k)))
            while sqlite3_step(s) == SQLITE_ROW { out.append((sqlite3_column_int64(s, 0), sqlite3_column_double(s, 1))) }
            fin(&s); return out
        }
    }

    // MARK: goals (the day, threaded)

    func goals(day: String) -> [GoldfishGoal] { goals(from: day, to: day) }
    /// Goals for every day in a range of yyyy-MM-dd keys (inclusive).
    func goals(from: String, to: String) -> [GoldfishGoal] {
        q.sync {
            var out: [GoldfishGoal] = []
            var s: OpaquePointer?
            guard sqlite3_prepare_v2(db, "SELECT id, day, title, intent, project, summary, steps, span_ids, people, contexts FROM goals WHERE day >= ? AND day <= ? ORDER BY day, id", -1, &s, nil) == SQLITE_OK else { return [] }
            bind(s, 1, from); bind(s, 2, to)
            var seen = Set<Int64>()
            while sqlite3_step(s) == SQLITE_ROW {
                var ids: [Int64] = []
                for id in GoldfishStore.listJSON(column(s, 7)).compactMap({ Int64($0) }) where seen.insert(id).inserted { ids.append(id) }   // one goal per activity
                out.append(GoldfishGoal(id: sqlite3_column_int64(s, 0), day: column(s, 1), title: column(s, 2), intent: column(s, 3), project: column(s, 4), summary: column(s, 5),
                                        steps: GoldfishStore.listJSON(column(s, 6)), spanIDs: ids, people: GoldfishStore.listJSON(column(s, 8)),
                                        contexts: GoldfishStore.jsonMeta(column(s, 9))))
            }
            fin(&s); return out.filter { !$0.spanIDs.isEmpty }
        }
    }
    /// Replace the day's goals and tag their spans.
    func replaceGoals(day: String, goals: [GoldfishGoal], narrative: String, sig: String, model: String) {
        q.sync {
            var s: OpaquePointer?
            if sqlite3_prepare_v2(db, "DELETE FROM goals WHERE day = ?", -1, &s, nil) == SQLITE_OK { bind(s, 1, day); sqlite3_step(s) }; fin(&s)
            if sqlite3_prepare_v2(db, "UPDATE spans SET goal_id = 0 WHERE date(start, 'unixepoch', 'localtime') = ?", -1, &s, nil) == SQLITE_OK { bind(s, 1, day); sqlite3_step(s) }; fin(&s)
            for g in goals {
                guard sqlite3_prepare_v2(db, "INSERT INTO goals(day, title, intent, project, summary, steps, span_ids, people, created, contexts) VALUES(?,?,?,?,?,?,?,?,?,?)", -1, &s, nil) == SQLITE_OK else { continue }
                bind(s, 1, day); bind(s, 2, g.title); bind(s, 3, g.intent); bind(s, 4, g.project); bind(s, 5, g.summary); bind(s, 6, GoldfishStore.jsonList(g.steps))
                bind(s, 7, GoldfishStore.jsonList(g.spanIDs.map(String.init))); bind(s, 8, GoldfishStore.jsonList(g.people)); sqlite3_bind_double(s, 9, Date().timeIntervalSince1970)
                bind(s, 10, GoldfishStore.metaJSON(g.contexts))
                sqlite3_step(s); fin(&s)
                let gid = sqlite3_last_insert_rowid(db)
                if !g.spanIDs.isEmpty, sqlite3_prepare_v2(db, "UPDATE spans SET goal_id = ? WHERE id IN (\(g.spanIDs.map(String.init).joined(separator: ",")))", -1, &s, nil) == SQLITE_OK { sqlite3_bind_int64(s, 1, gid); sqlite3_step(s) }
                fin(&s)
            }
            if sqlite3_prepare_v2(db, "INSERT INTO day_meta(day, narrative, sig, thought_at, model) VALUES(?,?,?,?,?) ON CONFLICT(day) DO UPDATE SET narrative = excluded.narrative, sig = excluded.sig, thought_at = excluded.thought_at, model = excluded.model", -1, &s, nil) == SQLITE_OK {
                bind(s, 1, day); bind(s, 2, narrative); bind(s, 3, sig); sqlite3_bind_double(s, 4, Date().timeIntervalSince1970); bind(s, 5, model); sqlite3_step(s)
            }
            fin(&s)
        }
    }
    func dayMeta(day: String) -> (narrative: String, sig: String, at: Double, model: String)? {
        q.sync {
            var s: OpaquePointer?
            guard sqlite3_prepare_v2(db, "SELECT narrative, sig, thought_at, model FROM day_meta WHERE day = ?", -1, &s, nil) == SQLITE_OK else { return nil }
            bind(s, 1, day)
            let r: (String, String, Double, String)? = sqlite3_step(s) == SQLITE_ROW ? (column(s, 0), column(s, 1), sqlite3_column_double(s, 2), column(s, 3)) : nil
            fin(&s)
            return r.map { (narrative: $0.0, sig: $0.1, at: $0.2, model: $0.3) }
        }
    }

    /// Every day's narrative, newest first.
    func narratives(from: String, to: String) -> [(day: String, narrative: String)] {
        q.sync {
            var out: [(String, String)] = []
            var s: OpaquePointer?
            guard sqlite3_prepare_v2(db, "SELECT day, narrative FROM day_meta WHERE day >= ? AND day <= ? AND narrative <> '' ORDER BY day DESC", -1, &s, nil) == SQLITE_OK else { return [] }
            bind(s, 1, from); bind(s, 2, to)
            while sqlite3_step(s) == SQLITE_ROW { out.append((column(s, 0), column(s, 1))) }
            fin(&s); return out.map { (day: $0.0, narrative: $0.1) }
        }
    }

    // MARK: the agenda

    func agenda(includeDismissed: Bool = false) -> [AgendaItem] {
        q.sync {
            var out: [AgendaItem] = []
            var s: OpaquePointer?
            guard sqlite3_prepare_v2(db, "SELECT id, kind, title, detail, status, due, source, since, done, dismissed, updated, entity FROM agenda \(includeDismissed ? "" : "WHERE dismissed = 0") ORDER BY kind, done, due = 0, due, id", -1, &s, nil) == SQLITE_OK else { return [] }
            while sqlite3_step(s) == SQLITE_ROW {
                out.append(AgendaItem(id: sqlite3_column_int64(s, 0), kind: column(s, 1), title: column(s, 2), detail: column(s, 3), status: column(s, 4), due: sqlite3_column_double(s, 5), source: column(s, 6), since: column(s, 7),
                                      entity: column(s, 11), done: sqlite3_column_int(s, 8) == 1, dismissed: sqlite3_column_int(s, 9) == 1, updated: sqlite3_column_double(s, 10)))
            }
            fin(&s); return out
        }
    }
    /// Replace the inferred agenda. Items you ticked or dismissed keep those marks when the new list names them again.
    func replaceAgenda(_ items: [AgendaItem]) {
        let old = agenda(includeDismissed: true)
        func norm(_ t: String) -> String { t.lowercased().filter { $0.isLetter || $0.isNumber } }
        q.sync {
            var s: OpaquePointer?
            if sqlite3_prepare_v2(db, "DELETE FROM agenda", -1, &s, nil) == SQLITE_OK { sqlite3_step(s) }; fin(&s)
            for var it in items {
                if let prev = old.first(where: { $0.kind == it.kind && (norm($0.title) == norm(it.title) || norm($0.title).hasPrefix(norm(it.title)) || norm(it.title).hasPrefix(norm($0.title))) }) {
                    it.done = it.done || prev.done; it.dismissed = prev.dismissed; if !prev.since.isEmpty { it.since = prev.since }
                }
                guard sqlite3_prepare_v2(db, "INSERT INTO agenda(kind, title, detail, status, due, source, since, done, dismissed, updated, entity) VALUES(?,?,?,?,?,?,?,?,?,?,?)", -1, &s, nil) == SQLITE_OK else { continue }
                bind(s, 1, it.kind); bind(s, 2, it.title); bind(s, 3, it.detail); bind(s, 4, it.status); sqlite3_bind_double(s, 5, it.due); bind(s, 6, it.source); bind(s, 7, it.since)
                sqlite3_bind_int(s, 8, it.done ? 1 : 0); sqlite3_bind_int(s, 9, it.dismissed ? 1 : 0); sqlite3_bind_double(s, 10, Date().timeIntervalSince1970); bind(s, 11, it.entity)
                sqlite3_step(s); fin(&s)
            }
        }
    }
    func setAgenda(id: Int64, done: Bool? = nil, dismissed: Bool? = nil) {
        q.sync {
            var s: OpaquePointer?
            if let done, sqlite3_prepare_v2(db, "UPDATE agenda SET done = ?, status = CASE WHEN ? = 1 THEN 'done' ELSE 'open' END, updated = ? WHERE id = ?", -1, &s, nil) == SQLITE_OK {
                sqlite3_bind_int(s, 1, done ? 1 : 0); sqlite3_bind_int(s, 2, done ? 1 : 0); sqlite3_bind_double(s, 3, Date().timeIntervalSince1970); sqlite3_bind_int64(s, 4, id); sqlite3_step(s)
            }
            fin(&s)
            if let dismissed, sqlite3_prepare_v2(db, "UPDATE agenda SET dismissed = ? WHERE id = ?", -1, &s, nil) == SQLITE_OK { sqlite3_bind_int(s, 1, dismissed ? 1 : 0); sqlite3_bind_int64(s, 2, id); sqlite3_step(s) }
            fin(&s)
        }
    }
    func agendaMeta(_ key: String) -> String? {
        q.sync {
            var s: OpaquePointer?
            guard sqlite3_prepare_v2(db, "SELECT value FROM agenda_meta WHERE key = ?", -1, &s, nil) == SQLITE_OK else { return nil }
            bind(s, 1, key)
            let v: String? = sqlite3_step(s) == SQLITE_ROW ? column(s, 0) : nil
            fin(&s); return v
        }
    }
    func setAgendaMeta(_ key: String, _ value: String) {
        q.sync {
            var s: OpaquePointer?
            if sqlite3_prepare_v2(db, "INSERT INTO agenda_meta(key, value) VALUES(?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value", -1, &s, nil) == SQLITE_OK { bind(s, 1, key); bind(s, 2, value); sqlite3_step(s) }
            fin(&s)
        }
    }

    // MARK: reads

    func spans(from: Double, to: Double) -> [GoldfishSpan] { spans(matching: "end >= \(from) AND start < \(to)") }
    /// Everything ever linked to one entity, oldest first.
    func spans(linkedTo entity: Int64) -> [GoldfishSpan] { spans(matching: "id IN (SELECT span_id FROM span_entities WHERE entity_id = \(entity))") }

    /// Days that have anything, newest first, as yyyy-MM-dd.
    func days() -> [String] {
        q.sync {
            var out: [String] = []
            var s: OpaquePointer?
            guard sqlite3_prepare_v2(db, "SELECT DISTINCT date(start, 'unixepoch', 'localtime') FROM spans ORDER BY 1 DESC LIMIT 90", -1, &s, nil) == SQLITE_OK else { return [] }
            while sqlite3_step(s) == SQLITE_ROW { out.append(column(s, 0)) }
            fin(&s)
            return out
        }
    }

    func sampleCount(from: Double, to: Double) -> Int {
        q.sync {
            var s: OpaquePointer?
            guard sqlite3_prepare_v2(db, "SELECT COUNT(*) FROM samples WHERE ts >= ? AND ts < ?", -1, &s, nil) == SQLITE_OK else { return 0 }
            sqlite3_bind_double(s, 1, from); sqlite3_bind_double(s, 2, to)
            let n = sqlite3_step(s) == SQLITE_ROW ? Int(sqlite3_column_int(s, 0)) : 0
            fin(&s); return n
        }
    }

    // MARK: rebuild (re-read every span with the current readers; merge fragments; drop junk)

    /// Re-derive identity, intent, project, evidence and entities for every span from its titles and typed inputs,
    /// merge consecutive fragments of the same activity, and delete entities nothing points at. LLM summaries and
    /// tags are kept. Goals are cleared so the day is threaded again.
    func rebuild() -> String {
        let before = spans(matching: "1").count
        let known = knownProjects()
        var all = spans(matching: "1")
        // 1. re-read
        for sp in all {
            let typed = inputs(forSpan: sp.id).map(\.input).filter { !DayMapParser.isChrome($0.text) }.map { $0.field == "copied" ? "copied: " + $0.text : $0.text }
            let titles = sampleTitles(span: sp.id)
            let r = DayMapParser.read(app: sp.app, title: sp.title, lines: [], typed: typed, knownProjects: known)
            var evidence = r.evidence
            for t in titles.prefix(3) where t != sp.title && !t.isEmpty { let (c, _) = DayMapParser.stripSpinner(t); if !evidence.contains(where: { $0.hasSuffix(c) }) { evidence.append("window: " + c) } }
            let keepLLM = sp.llmTouched                                                    // links the models added stay; the readers add theirs on top
            updateSpan(sp.id, cleanTitle: r.cleanTitle, label: r.label, summary: keepLLM ? nil : r.label, intent: keepLLM && !sp.intent.isEmpty ? nil : r.intent.rawValue,
                       project: sp.project.isEmpty ? r.project : nil, confidence: r.confidence, evidence: Array(evidence.prefix(12)))
            record(r, on: sp.id)
        }
        // 2. merge consecutive fragments of one activity
        all = spans(matching: "1")
        var merged = 0
        var i = 1
        while i < all.count {
            let prev = all[i - 1], cur = all[i]
            if prev.app == cur.app, prev.cleanTitle == cur.cleanTitle, !prev.cleanTitle.isEmpty, cur.start - prev.end <= 240 {
                q.sync {
                    var s: OpaquePointer?
                    for sql in ["UPDATE samples SET span_id = ? WHERE span_id = ?", "UPDATE inputs SET span_id = ? WHERE span_id = ?",
                                "INSERT OR IGNORE INTO span_entities(span_id, entity_id, weight, rel) SELECT ?, entity_id, weight, rel FROM span_entities WHERE span_id = ?",
                                "DELETE FROM span_entities WHERE span_id = ?", "DELETE FROM spans WHERE id = ?", "DELETE FROM span_vec WHERE span_id = ?"] {
                        guard sqlite3_prepare_v2(db, sql, -1, &s, nil) == SQLITE_OK else { fin(&s); continue }
                        if sql.contains("?, entity_id") || sql.hasPrefix("UPDATE") { sqlite3_bind_int64(s, 1, prev.id); sqlite3_bind_int64(s, 2, cur.id) } else { sqlite3_bind_int64(s, 1, cur.id) }
                        sqlite3_step(s); fin(&s)
                    }
                }
                q.sync {                                                                 // goals that named the fragment now name the survivor
                    var s: OpaquePointer?
                    if sqlite3_prepare_v2(db, "UPDATE goals SET span_ids = REPLACE(span_ids, ?, ?) WHERE span_ids LIKE ?", -1, &s, nil) == SQLITE_OK {
                        bind(s, 1, "\"\(cur.id)\""); bind(s, 2, "\"\(prev.id)\""); bind(s, 3, "%\"\(cur.id)\"%"); sqlite3_step(s)
                    }
                    fin(&s)
                }
                var ev = prev.evidence; for e in cur.evidence where !ev.contains(e) { ev.append(e) }
                let takeLLM = !prev.llmTouched && cur.llmTouched
                updateSpan(prev.id, end: max(prev.end, cur.end), title: cur.title, summary: takeLLM ? cur.summary : nil, intent: takeLLM ? cur.intent : nil, project: prev.project.isEmpty ? cur.project : nil,
                           tags: takeLLM ? cur.tags : nil, evidence: Array(ev.prefix(12)), samples: prev.samples + cur.samples)
                all[i - 1].end = max(prev.end, cur.end); all[i - 1].evidence = ev; all[i - 1].samples += cur.samples
                if takeLLM { all[i - 1].tags = cur.tags; all[i - 1].summary = cur.summary }
                all.remove(at: i); merged += 1
            } else { i += 1 }
        }
        // 3. embeddings for what is left
        for sp in spans(matching: "1") {
            let v = GoldfishText.embed(([sp.label, sp.summary, sp.project] + sp.evidence.prefix(4)).joined(separator: " "))
            updateSpan(sp.id, vector: v); setVector(span: sp.id, v)
        }
        // 4. one row per person, no junk, no orphans; goals and narratives are kept
        let entBefore = count("entities")
        let tidied = tidy()
        exec("UPDATE spans SET goal_id = 0 WHERE goal_id NOT IN (SELECT id FROM goals)")
        return "spans \(before) → \(before - merged) (\(merged) fragments merged) · entities \(entBefore) → \(count("entities")) (\(tidied))"
    }
    /// Merge duplicate people, fold topics that are really projects, drop junk, delete orphans. Safe to run any time.
    @discardableResult
    func tidy() -> String {
        var merged = 0, dropped = 0
        func rows(_ sql: String) -> [(Int64, String, String)] {
            q.sync {
                var out: [(Int64, String, String)] = []
                var s: OpaquePointer?
                guard sqlite3_prepare_v2(db, sql, -1, &s, nil) == SQLITE_OK else { return [] }
                while sqlite3_step(s) == SQLITE_ROW { out.append((sqlite3_column_int64(s, 0), column(s, 1), column(s, 2))) }
                fin(&s); return out
            }
        }
        func absorb(_ loser: Int64, into winner: Int64) {
            guard loser != winner else { return }
            exec("""
            INSERT OR IGNORE INTO span_entities(span_id, entity_id, weight, rel) SELECT span_id, \(winner), weight, rel FROM span_entities WHERE entity_id = \(loser);
            DELETE FROM span_entities WHERE entity_id = \(loser);
            INSERT OR IGNORE INTO entity_links(a, b, rel, weight) SELECT CASE WHEN a = \(loser) THEN \(winner) ELSE a END, CASE WHEN b = \(loser) THEN \(winner) ELSE b END, rel, weight FROM entity_links WHERE a = \(loser) OR b = \(loser);
            DELETE FROM entity_links WHERE a = \(loser) OR b = \(loser) OR a = b;
            DELETE FROM entities WHERE id = \(loser);
            """)
            if vecOK { exec("DELETE FROM entity_vec WHERE entity_id = \(loser)") }
            merged += 1
        }
        // "Beta Two, Iota": two people recorded as one
        for (id, name, _) in rows("SELECT id, name, meta FROM entities WHERE kind = 'person' AND (name LIKE '%,%' OR name LIKE '% and %')") {
            let parts = DayMapThinker.names([name])
            guard !parts.isEmpty else { continue }
            for part in parts {
                let pid = entityID(DayEntity(kind: .person, name: part, rel: "with", weight: 2))
                exec("INSERT OR IGNORE INTO span_entities(span_id, entity_id, weight, rel) SELECT span_id, \(pid), weight, rel FROM span_entities WHERE entity_id = \(id)")
            }
            exec("DELETE FROM span_entities WHERE entity_id = \(id); DELETE FROM entity_links WHERE a = \(id) OR b = \(id); DELETE FROM entities WHERE id = \(id)")
            dropped += 1
        }
        // everyone a goal names is linked to that goal's activities (so a person the models found is never lost)
        for g in goals(from: "0000-00-00", to: "9999-12-31") {
            for name in g.people where DayMapParser.looksLikePersonName(name) || name.contains(".") {
                let pid = entityID(DayEntity(kind: .person, name: name, rel: "with", weight: 2))
                for sid in g.spanIDs { link(span: sid, entity: pid, weight: 2, rel: "with") }
            }
        }
        // people: the fuller spelling absorbs the others
        let people = rows("SELECT id, name, meta FROM entities WHERE kind = 'person' ORDER BY length(replace(name, '-', '')) DESC, instr(name, '-') ASC, (SELECT COUNT(*) FROM span_entities WHERE entity_id = entities.id) DESC")
        var kept: [(Int64, String)] = []
        for p in people {
            if let w = kept.first(where: { DayMapParser.sameName($0.1, p.1) }) { absorb(p.0, into: w.0) } else { kept.append((p.0, p.1)) }
        }
        // junk people: bots, tools, project names, fragments
        let projectNames = Set(rows("SELECT id, name, '' FROM entities WHERE kind IN ('project', 'repo', 'tool')").map { $0.1.lowercased() })
        for (id, name, _) in rows("SELECT id, name, meta FROM entities WHERE kind = 'person'") {
            let l = name.lowercased()
            let junk = DayMapParser.notPeople.contains(l) || l.hasSuffix("calendar") || projectNames.contains(l) || (name.count < 3) || (!name.contains(" ") && !name.contains(".") && name.count < 4)
            if !junk, !DayMapParser.looksLikePersonName(name), name.contains(" ") {                      // "Sample Daily Standup": a place you talked, not a person
                absorb(id, into: entityID(DayEntity(kind: .topic, name: name, rel: "about", weight: 1))); continue
            }
            if junk || !DayMapParser.looksLikePersonName(name) { exec("DELETE FROM span_entities WHERE entity_id = \(id); DELETE FROM entity_links WHERE a = \(id) OR b = \(id); DELETE FROM entities WHERE id = \(id)"); dropped += 1 }
        }
        // topics that are really projects or tools; pages that are really documents; projects that are really files or scratch folders
        let projects = rows("SELECT id, name, '' FROM entities WHERE kind = 'project'")
        let tools = rows("SELECT id, name, '' FROM entities WHERE kind = 'tool'")
        for (id, name, _) in rows("SELECT id, name, '' FROM entities WHERE kind = 'topic'") {
            if let p = projects.first(where: { $0.1.lowercased() == name.lowercased() }) { absorb(id, into: p.0) }
            else if tools.contains(where: { $0.1.lowercased() == name.lowercased() }) || name.count < 4 || DayMapParser.isChrome(name) { exec("DELETE FROM span_entities WHERE entity_id = \(id); DELETE FROM entities WHERE id = \(id)"); dropped += 1 }
        }
        let docs = rows("SELECT id, name, '' FROM entities WHERE kind = 'doc'")
        for (id, name, _) in rows("SELECT id, name, '' FROM entities WHERE kind = 'page'") {
            if let d = docs.first(where: { $0.1.lowercased() == name.lowercased() }) { absorb(id, into: d.0) }
        }
        for (id, name, _) in projects where !DayMapParser.looksLikeFolder(name) && !DayMapParser.looksLikeFolder(name.lowercased()) {
            exec("DELETE FROM span_entities WHERE entity_id = \(id); DELETE FROM entity_links WHERE a = \(id) OR b = \(id); DELETE FROM entities WHERE id = \(id)"); dropped += 1
        }
        // repos that are really branches ("release/09oct2026"); searches that are really sites ("promptstack.internal")
        for (id, name, _) in rows("SELECT id, name, '' FROM entities WHERE kind = 'repo'") {
            if let first = name.split(separator: "/").first, DayMapParser.repoDenyFirst.contains(first.lowercased()) {
                exec("DELETE FROM span_entities WHERE entity_id = \(id); DELETE FROM entity_links WHERE a = \(id) OR b = \(id); DELETE FROM entities WHERE id = \(id)"); dropped += 1
            }
        }
        for (id, name, _) in rows("SELECT id, name, '' FROM entities WHERE kind = 'search'") {
            if DayMapParser.isShellNoise(name, app: "Terminal") || DayMapParser.isChrome(name) { exec("DELETE FROM span_entities WHERE entity_id = \(id); DELETE FROM entities WHERE id = \(id)"); dropped += 1; continue }
            if !name.contains(" "), let m = DayMapParser.first(#"^([a-z0-9-]+(?:\.[a-z0-9-]+)+)(/.*)?$"#, in: name.lowercased()) {
                let site = entityID(DayEntity(kind: .site, name: m[1], rel: "about", weight: 1))
                absorb(id, into: site)
            }
        }
        // searches: "alph" and "alpha" typed on the way to "alpha one" are one search; anything under 4 letters is noise
        let searches = rows("SELECT id, name, '' FROM entities WHERE kind = 'search' ORDER BY length(name) DESC")
        let others = rows("SELECT id, name, kind FROM entities WHERE kind IN ('person', 'channel', 'project', 'repo', 'ticket', 'pr', 'page', 'doc', 'file', 'topic', 'tool')")
        for (i, (id, name, _)) in searches.enumerated() {
            let l = name.lowercased()
            let oneWord = !name.contains(" ")
            // a typed "alph" or "omicr" was a lookup of a person or a thing the map already knows: it becomes a mention of them
            if l.count >= 3, let target = others.first(where: { o in let n = o.1.lowercased(); return n.hasPrefix(l) || n.split(separator: " ").contains { $0.hasPrefix(l) } || (o.2 == "person" && DayMapParser.sameName(o.1, name)) }) {
                exec("INSERT OR IGNORE INTO span_entities(span_id, entity_id, weight, rel) SELECT span_id, \(target.0), 1, 'mentions' FROM span_entities WHERE entity_id = \(id)")
                exec("DELETE FROM span_entities WHERE entity_id = \(id); DELETE FROM entities WHERE id = \(id)"); merged += 1; continue
            }
            let junk = name.count < 4 || DayMapParser.isChrome(name) || (oneWord && name.count <= 6) || l.hasPrefix("~/") || l.hasPrefix("cd ") || l.contains(" cd ")
            if junk { exec("DELETE FROM span_entities WHERE entity_id = \(id); DELETE FROM entities WHERE id = \(id)"); dropped += 1; continue }
            if let longer = searches[..<i].first(where: { $0.1.lowercased().hasPrefix(l) && $0.1.count > name.count }) { absorb(id, into: longer.0) }
        }
        // a page titled with a ticket key ("ABC-200: sample page…") is that ticket; the rest of its title becomes the ticket's
        func lit(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "''") + "'" }
        func isFile(_ n: String) -> Bool { let l = n.lowercased(); return DayMapParser.fileExts.contains { l.hasSuffix("." + $0) } }
        for (id, name, _) in rows("SELECT id, name, '' FROM entities WHERE kind IN ('page', 'doc')") where !isFile(name) {
            guard let key = DayMapParser.tickets(in: name).first, name.lowercased().hasPrefix(key.lowercased()) else { continue }
            let tid = entityID(DayEntity(kind: .ticket, name: key, rel: "about", weight: 1.5))
            let title = name.dropFirst(key.count).trimmingCharacters(in: CharacterSet(charactersIn: ":-–—").union(.whitespaces))
            if !title.isEmpty { exec("UPDATE entities SET meta = json_set(CASE WHEN meta = '' THEN '{}' ELSE meta END, '$.title', \(lit(String(title.prefix(120))))) WHERE id = \(tid) AND json_extract(CASE WHEN meta = '' THEN '{}' ELSE meta END, '$.title') IS NULL") }
            absorb(id, into: tid)
        }
        // one thing, one node: the same name under two kinds ("example-org" as repo and project, "#12" as pr and ticket) is one
        // entity; the kind with the most activities keeps it, except that a file name stays a file and a pr beats a ticket
        var byName: [String: [(id: Int64, kind: String, spans: Int)]] = [:]
        for (id, name, kindCount) in rows("SELECT e.id, e.name, e.kind || '|' || (SELECT COUNT(*) FROM span_entities WHERE entity_id = e.id) FROM entities e WHERE e.kind NOT IN ('person', 'channel', 'tool', 'search')") {
            let parts = kindCount.split(separator: "|")
            byName[name.lowercased(), default: []].append((id, String(parts.first ?? ""), Int(parts.last ?? "") ?? 0))
        }
        for (lname, group) in byName where group.count > 1 {
            let file = isFile(lname)
            func rank(_ k: String) -> Int { file && k == "file" ? 3 : k == "pr" ? 2 : k == "topic" ? -1 : 0 }
            guard let winner = group.max(by: { (rank($0.kind), $0.spans) < (rank($1.kind), $1.spans) }) else { continue }
            for g in group where g.id != winner.id { absorb(g.id, into: winner.id) }
        }
        exec("UPDATE spans SET summary = rtrim(summary, ' ·'), label = rtrim(label, ' ·') WHERE summary LIKE '%·' OR summary LIKE '%· ' OR label LIKE '%·' OR label LIKE '%· '")
        // paste wrappers that leaked into typed text are not what was typed
        for (id, text, _) in rows("SELECT id, text, '' FROM inputs WHERE text LIKE '%pasted_content%'") {
            exec("UPDATE inputs SET text = \(lit(DayMapParser.stripWrappers(text))) WHERE id = \(id)")
        }
        exec("DELETE FROM entity_links WHERE a NOT IN (SELECT id FROM entities) OR b NOT IN (SELECT id FROM entities)")
        exec("DELETE FROM entities WHERE id NOT IN (SELECT entity_id FROM span_entities) AND id NOT IN (SELECT a FROM entity_links) AND id NOT IN (SELECT b FROM entity_links)")
        if vecOK { exec("DELETE FROM entity_vec WHERE entity_id NOT IN (SELECT id FROM entities)") }
        return "\(merged) merged, \(dropped) dropped"
    }
    private func count(_ table: String) -> Int {
        q.sync {
            var s: OpaquePointer?
            guard sqlite3_prepare_v2(db, "SELECT COUNT(*) FROM \(table)", -1, &s, nil) == SQLITE_OK else { return 0 }
            let n = sqlite3_step(s) == SQLITE_ROW ? Int(sqlite3_column_int(s, 0)) : 0
            fin(&s); return n
        }
    }
    func sampleTitles(span id: Int64) -> [String] {
        q.sync {
            var out: [String] = []
            var s: OpaquePointer?
            guard sqlite3_prepare_v2(db, "SELECT DISTINCT title FROM samples WHERE span_id = ? ORDER BY ts DESC LIMIT 6", -1, &s, nil) == SQLITE_OK else { return [] }
            sqlite3_bind_int64(s, 1, id)
            while sqlite3_step(s) == SQLITE_ROW { out.append(column(s, 0)) }
            fin(&s); return out
        }
    }
}

// MARK: - Understanding helpers (pure functions, usable from any thread)

enum GoldfishText {
    /// Sentence embedding on device (NaturalLanguage), or a hashed bag of words when the model isn't available.
    static func embed(_ text: String) -> [Float] {
        if let e = NLEmbedding.sentenceEmbedding(for: .english), let v = e.vector(for: String(text.prefix(400))) { return v.map(Float.init) }
        var v = [Float](repeating: 0, count: 256)
        for w in text.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }) where w.count > 2 {
            var h: UInt32 = 2166136261
            for b in w.utf8 { h = (h ^ UInt32(b)) &* 16777619 }
            v[Int(h % 256)] += 1
        }
        let n = sqrt(v.reduce(0) { $0 + $1 * $1 })
        return n > 0 ? v.map { $0 / n } : v
    }

}

// MARK: - Self-test (`Morgan --daymap-selftest`): synthetic screens through the readers, the store, the graph and the vector queries

extension GoldfishStore {
    static func selfTest() -> String {
        var out: [String] = []
        let cases: [(app: String, title: String, text: [String], typed: [String])] = [
            ("Slack", "morgan-dev (Channel) - Example - 2 new items - Slack", ["Gamma Three  10:42 AM", "can we ship the mood colours today?", "Aravind S  10:44 AM", "yes, after the PR review ABC-1234"], ["sure, after lunch @delta"]),
            ("Code", "HoloMood.swift — morgan", ["import Foundation", "enum HoloMood", "case calm, happy, proud"], []),
            ("Arc", "Fix mood colours · Pull Request #42 · iamaravinds/morgan", [], []),
            ("Warp", "◐ morgan", ["⏵⏵ bypass permissions on (shift+tab to cycle)"], ["make the hammer loop shine"]),
            ("Warp", "user@mac:~/code/example-org/example-repo", ["$ gh repo clone example-org/example-repo", "$ swift build", "error: no such module"], []),
            ("Claude", "Claude", [], ["This is a sample sentence and not a search.\ngh repo clone example-org/example-repo"]),
        ]
        for c in cases {
            let r = DayMapParser.read(app: c.app, title: c.title, lines: c.text, typed: c.typed, knownProjects: ["morgan"])
            out.append("\(c.app): \(r.label) · \(r.intent.rawValue) \(Int(r.confidence * 100))% · project=\(r.project) · \(r.entities.filter { $0.kind != .tool }.map { "\($0.kind.rawValue):\($0.name)" }) · links=\(r.links.count)")
        }
        guard let store = GoldfishStore(path: ":memory:") else { return (out + ["store: open failed"]).joined(separator: "\n") }
        out.append("store: vec=\(store.vecOK)")
        let now = Date().timeIntervalSince1970
        for (i, c) in cases.enumerated() {
            let r = DayMapParser.read(app: c.app, title: c.title, lines: c.text, typed: c.typed, knownProjects: ["morgan"])
            let id = store.openSpan(start: now + Double(i * 300), title: c.title, reading: r)
            let v = GoldfishText.embed(([r.label] + r.evidence.prefix(4)).joined(separator: " "))
            store.updateSpan(id, end: now + Double(i * 300 + 240), vector: v, samples: 8)
            store.setVector(span: id, v)
            store.record(r, on: id)
        }
        let hits = store.nearestSpans(GoldfishText.embed("chatting with the team about shipping"), k: 2)
        out.append("knn('chatting with the team about shipping') → \(hits.map { "span \($0.0) d=\(String(format: "%.2f", $0.1))" })")
        let rows = store.entityRows(from: now - 1, to: now + 10_000)
        out.append("entities linked: \(rows.count) · people: \(rows.filter { $0.kind == .person }.map(\.name)) · links: \(store.entityLinks(among: Set(rows.map(\.id))).links.count)")
        let spans = store.spans(from: now - 1, to: now + 10_000)
        let graph = DayMapGraph.build(day: Date(timeIntervalSince1970: now), spans: spans, entities: rows, links: store.entityLinks(among: Set(rows.map(\.id))), inputs: [], goals: DayMapGraph.heuristicGoals(spans, day: "test", entities: rows), narrative: "", sampleCount: 40)
        out.append("graph: \(graph.nodes.count) nodes · \(graph.edges.count) edges · goals: \(graph.goals.map(\.title)) · hubs: \(graph.nodes.filter { $0.hub }.map(\.name))")
        out.append("json bytes: \(graph.json().count) · map points: \(graph.mapPoints().count)")
        let same = [("alpha.one", "Alpha One"), ("Betatwo", "Beta Two"), ("Epsilom", "Epsilon Five"), ("Beta", "Beta Two"), ("@gamma", "Gamma Three")].map { DayMapParser.sameName($0.0, $0.1) }
        let different = [("Beta Two", "Beta Four"), ("Gamma", "Delta"), ("Alpha One", "Zeta A G")].map { DayMapParser.sameName($0.0, $0.1) }
        out.append("names: same=\(same) different=\(different)")
        out.append("folders: \([".env", "required", "scratch-2026-10-01-25c7f0", "handoffs", "morgan", "QA-framework"].map { "\($0)=\(DayMapParser.looksLikeFolder($0))" }.joined(separator: " "))")
        out.append("people split: \(DayMapThinker.names(["Beta Two, Iota", "Gamma and Delta", "Google Calendar", "alpha.one"]))")
        return out.joined(separator: "\n")
    }
}

// MARK: - Keeping the store lean

/// How long the day map keeps what, in days; 0 means forever.
struct RetentionPolicy: Equatable {
    var samplesDays = 30          // raw 30-second samples: evidence for a rebuild, nothing the map shows
    var inputsDays = 90           // what was typed and copied: the most sensitive data, the shortest life
    var archiveDays = 365         // activities older than this are written to archive files and leave the database
    static let `default` = RetentionPolicy()
}
struct MaintenanceReport {
    var samplesDeleted = 0, inputsDeleted = 0, spansArchived = 0, goalsArchived = 0, vectorsDropped = 0
    var bytesBefore = 0, bytesAfter = 0
    var vacuumed = false
    var archiveFiles: [String] = []
    var text: String {
        var parts: [String] = []
        if samplesDeleted > 0 { parts.append("\(samplesDeleted) samples expired") }
        if inputsDeleted > 0 { parts.append("\(inputsDeleted) typed entries expired") }
        if spansArchived > 0 { parts.append("\(spansArchived) activities and \(goalsArchived) goals archived" + (archiveFiles.isEmpty ? "" : " to \(archiveFiles.joined(separator: ", "))")) }
        if vectorsDropped > 0 { parts.append("\(vectorsDropped) duplicate vectors dropped") }
        parts.append(vacuumed ? "compacted" : "journal folded back")
        return parts.joined(separator: " · ") + " · \(GoldfishStore.bytes(bytesBefore)) → \(GoldfishStore.bytes(bytesAfter))"
    }
}
extension GoldfishStore {
    static var archiveDir: URL { Settings.dir.appendingPathComponent("Archive") }
    static func bytes(_ n: Int) -> String { n >= 1_000_000 ? String(format: "%.1f MB", Double(n) / 1e6) : n >= 1000 ? String(format: "%.0f KB", Double(n) / 1e3) : "\(n) B" }
    static func fileSize(_ url: URL) -> Int { (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0 }
    static func appender(_ file: URL) -> FileHandle? {
        if !FileManager.default.fileExists(atPath: file.path) { FileManager.default.createFile(atPath: file.path, contents: nil) }
        guard let h = try? FileHandle(forWritingTo: file) else { return nil }
        _ = try? h.seekToEnd(); return h
    }
    /// What the store weighs: the database, its journal, the archives, and the row counts the settings pane shows.
    func footprint() -> (database: Int, journal: Int, archive: Int, rows: [String: Int]) {
        let db = GoldfishStore.fileSize(GoldfishStore.file), wal = GoldfishStore.fileSize(URL(fileURLWithPath: GoldfishStore.file.path + "-wal"))
        let arch = ((try? FileManager.default.contentsOfDirectory(at: GoldfishStore.archiveDir, includingPropertiesForKeys: nil)) ?? []).reduce(0) { $0 + GoldfishStore.fileSize($1) }
        var rows: [String: Int] = [:]
        for t in ["spans", "samples", "inputs", "entities", "goals", "agenda"] { rows[t] = count(t) }
        return (db, wal, arch, rows)
    }
    /// The nightly pass (also `daymap.maintain`): expire samples and typed text, write old activities, goals and narratives
    /// to archive files and drop them, drop the vector blobs the vector tables already hold, fold the journal back and
    /// compact when it is worth it. The map and reports keep everything within the archive age.
    func maintain(policy: RetentionPolicy = .default, now: Date = Date(), archiveTo dir: URL = GoldfishStore.archiveDir, path: String = GoldfishStore.file.path) -> MaintenanceReport {
        var r = MaintenanceReport()
        let dbURL = URL(fileURLWithPath: path), walURL = URL(fileURLWithPath: path + "-wal")
        r.bytesBefore = GoldfishStore.fileSize(dbURL) + GoldfishStore.fileSize(walURL)
        let t = now.timeIntervalSince1970
        func changes(_ sql: String) -> Int { q.sync { _ = sqlite3_exec(db, sql, nil, nil, nil); return Int(sqlite3_changes(db)) } }
        func ids(_ sql: String) -> [Int64] {
            q.sync { var out: [Int64] = []; var s: OpaquePointer?; guard sqlite3_prepare_v2(db, sql, -1, &s, nil) == SQLITE_OK else { return [] }; while sqlite3_step(s) == SQLITE_ROW { out.append(sqlite3_column_int64(s, 0)) }; fin(&s); return out }
        }
        func write(_ obj: [String: Any], to file: URL, _ files: inout Set<String>) {
            guard let data = try? JSONSerialization.data(withJSONObject: obj), let h = GoldfishStore.appender(file) else { return }
            h.write(data); h.write(Data([0x0A])); try? h.close(); files.insert(file.lastPathComponent)
        }
        if policy.samplesDays > 0 { r.samplesDeleted = changes("DELETE FROM samples WHERE ts < \(t - Double(policy.samplesDays) * 86400)") }
        if policy.inputsDays > 0 {
            let cutoff = t - Double(policy.inputsDays) * 86400
            if vecOK { for id in ids("SELECT id FROM inputs WHERE ts < \(cutoff)") { exec("DELETE FROM input_vec WHERE input_id = \(id)") } }
            r.inputsDeleted = changes("DELETE FROM inputs WHERE ts < \(cutoff)")
        }
        if policy.archiveDays > 0 {
            let cutoff = t - Double(policy.archiveDays) * 86400
            let old = spans(from: 0, to: cutoff).filter { $0.end < cutoff }
            if !old.isEmpty {
                try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let month = DateFormatter(); month.dateFormat = "yyyy-MM"
                var files: Set<String> = []
                for sp in old {
                    let file = dir.appendingPathComponent("daymap-\(month.string(from: Date(timeIntervalSince1970: sp.start))).jsonl")
                    let ents = q.sync { () -> [[String: String]] in
                        var out: [[String: String]] = []; var s: OpaquePointer?
                        guard sqlite3_prepare_v2(db, "SELECT e.kind, e.name, se.rel FROM span_entities se JOIN entities e ON e.id = se.entity_id WHERE se.span_id = ?", -1, &s, nil) == SQLITE_OK else { return [] }
                        sqlite3_bind_int64(s, 1, sp.id)
                        while sqlite3_step(s) == SQLITE_ROW { out.append(["kind": column(s, 0), "name": column(s, 1), "rel": column(s, 2)]) }
                        fin(&s); return out
                    }
                    write(["type": "activity", "id": sp.id, "start": sp.start, "end": sp.end, "app": sp.app, "label": sp.label, "summary": sp.summary, "intent": sp.intent, "project": sp.project, "why": sp.why,
                           "actions": Dictionary(sp.actions.map { ($0.entity, $0.action) }, uniquingKeysWith: { a, _ in a }), "entities": ents, "evidence": sp.evidence], to: file, &files)
                    if vecOK { for id in ids("SELECT id FROM inputs WHERE span_id = \(sp.id)") { exec("DELETE FROM input_vec WHERE input_id = \(id)") }; exec("DELETE FROM span_vec WHERE span_id = \(sp.id)") }
                    exec("DELETE FROM span_entities WHERE span_id = \(sp.id); DELETE FROM samples WHERE span_id = \(sp.id); DELETE FROM inputs WHERE span_id = \(sp.id); DELETE FROM spans WHERE id = \(sp.id)")
                    r.spansArchived += 1
                }
                let dayKey = GoldfishReport.dayFormat.string(from: Date(timeIntervalSince1970: cutoff))
                for g in goals(from: "0000-00-00", to: dayKey) where g.day < dayKey {
                    write(["type": "goal", "day": g.day, "title": g.title, "intent": g.intent, "project": g.project, "summary": g.summary, "steps": g.steps, "people": g.people, "contexts": g.contexts],
                          to: dir.appendingPathComponent("daymap-\(String(g.day.prefix(7))).jsonl"), &files)
                    r.goalsArchived += 1
                }
                for n in narratives(from: "0000-00-00", to: dayKey) where n.day < dayKey {
                    write(["type": "day", "day": n.day, "narrative": n.narrative], to: dir.appendingPathComponent("daymap-\(String(n.day.prefix(7))).jsonl"), &files)
                }
                exec("DELETE FROM goals WHERE day < '\(dayKey)'; DELETE FROM day_meta WHERE day < '\(dayKey)'")
                exec("DELETE FROM entities WHERE id NOT IN (SELECT entity_id FROM span_entities) AND id NOT IN (SELECT a FROM entity_links) AND id NOT IN (SELECT b FROM entity_links)")
                if vecOK { exec("DELETE FROM entity_vec WHERE entity_id NOT IN (SELECT id FROM entities)") }
                r.archiveFiles = files.sorted()
            }
        }
        // the vector tables hold every embedding; the blob copy in spans is dead weight once they exist
        if vecOK { r.vectorsDropped = changes("UPDATE spans SET vec = NULL WHERE vec IS NOT NULL AND start < \(t - 7 * 86400)") }
        exec("PRAGMA wal_checkpoint(TRUNCATE); PRAGMA optimize")
        let pages = q.sync { () -> (Int, Int) in
            func one(_ sql: String) -> Int { var s: OpaquePointer?; guard sqlite3_prepare_v2(db, sql, -1, &s, nil) == SQLITE_OK else { return 0 }; let v = sqlite3_step(s) == SQLITE_ROW ? Int(sqlite3_column_int64(s, 0)) : 0; fin(&s); return v }
            return (one("PRAGMA page_count"), one("PRAGMA freelist_count"))
        }
        if pages.1 > max(64, pages.0 / 10) || r.vectorsDropped > 0 || r.spansArchived > 0 { exec("VACUUM"); r.vacuumed = true; exec("PRAGMA wal_checkpoint(TRUNCATE)") }
        r.bytesAfter = GoldfishStore.fileSize(dbURL) + GoldfishStore.fileSize(walURL)
        return r
    }
}
