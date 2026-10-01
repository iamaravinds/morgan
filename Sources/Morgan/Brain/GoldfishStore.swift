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
    var minutes: Double { max(0.5, (end - start) / 60) }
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
            """)
            // 2026-10-01: the map learned what things are
            for (col, decl) in [("clean_title", "TEXT DEFAULT ''"), ("label", "TEXT DEFAULT ''"), ("intent", "TEXT DEFAULT ''"), ("project", "TEXT DEFAULT ''"),
                                ("evidence", "TEXT DEFAULT ''"), ("goal_id", "INTEGER DEFAULT 0"), ("confidence", "REAL DEFAULT 0")] { addColumn("spans", col, decl) }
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

    private func exec(_ sql: String) { q.sync { sqlite3_exec(db, sql, nil, nil, nil) } }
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
                    confidence: Double? = nil, tags: [String]? = nil, keywords: [String]? = nil, evidence: [String]? = nil, vector: [Float]? = nil, samples: Int? = nil, goalID: Int64? = nil) {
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
            if let vector { set("vec") { [self] st, idx in vector.withUnsafeBufferPointer { buf in _ = sqlite3_bind_blob(st, idx, buf.baseAddress, Int32(buf.count * 4), transient) } } }
            if let samples { set("samples") { sqlite3_bind_int($0, $1, Int32(samples)) } }
            if let goalID { set("goal_id") { sqlite3_bind_int64($0, $1, goalID) } }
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
    /// One row per (kind, name); its embedding is written the first time it is seen; meta keys are merged in.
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
    private static let spanColumns = "id, start, end, app, title, summary, tags, keywords, vec, samples, clean_title, label, intent, project, confidence, evidence, goal_id"
    private func readSpan(_ s: OpaquePointer?) -> GoldfishSpan {
        var vec: [Float] = []
        if let p = sqlite3_column_blob(s, 8) { let n = Int(sqlite3_column_bytes(s, 8)) / 4; vec = Array(UnsafeBufferPointer(start: p.assumingMemoryBound(to: Float.self), count: n)) }
        func list(_ i: Int32) -> [String] { column(s, i).split(separator: ",").map(String.init).filter { !$0.isEmpty } }
        let label = column(s, 11), summary = column(s, 5)
        return GoldfishSpan(id: sqlite3_column_int64(s, 0), start: sqlite3_column_double(s, 1), end: sqlite3_column_double(s, 2), app: column(s, 3), title: column(s, 4),
                            cleanTitle: column(s, 10), label: label.isEmpty ? summary : label, summary: summary, intent: column(s, 12), project: column(s, 13), confidence: sqlite3_column_double(s, 14),
                            tags: list(6), keywords: list(7), evidence: GoldfishStore.listJSON(column(s, 15)), vector: vec, samples: Int(sqlite3_column_int(s, 9)), goalID: sqlite3_column_int64(s, 16))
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

    func goals(day: String) -> [GoldfishGoal] {
        q.sync {
            var out: [GoldfishGoal] = []
            var s: OpaquePointer?
            guard sqlite3_prepare_v2(db, "SELECT id, day, title, intent, project, summary, steps, span_ids, people FROM goals WHERE day = ? ORDER BY id", -1, &s, nil) == SQLITE_OK else { return [] }
            bind(s, 1, day)
            while sqlite3_step(s) == SQLITE_ROW {
                out.append(GoldfishGoal(id: sqlite3_column_int64(s, 0), day: column(s, 1), title: column(s, 2), intent: column(s, 3), project: column(s, 4), summary: column(s, 5),
                                        steps: GoldfishStore.listJSON(column(s, 6)), spanIDs: GoldfishStore.listJSON(column(s, 7)).compactMap { Int64($0) }, people: GoldfishStore.listJSON(column(s, 8))))
            }
            fin(&s); return out
        }
    }
    /// Replace the day's goals and tag their spans.
    func replaceGoals(day: String, goals: [GoldfishGoal], narrative: String, sig: String, model: String) {
        q.sync {
            var s: OpaquePointer?
            if sqlite3_prepare_v2(db, "DELETE FROM goals WHERE day = ?", -1, &s, nil) == SQLITE_OK { bind(s, 1, day); sqlite3_step(s) }; fin(&s)
            if sqlite3_prepare_v2(db, "UPDATE spans SET goal_id = 0 WHERE date(start, 'unixepoch', 'localtime') = ?", -1, &s, nil) == SQLITE_OK { bind(s, 1, day); sqlite3_step(s) }; fin(&s)
            for g in goals {
                guard sqlite3_prepare_v2(db, "INSERT INTO goals(day, title, intent, project, summary, steps, span_ids, people, created) VALUES(?,?,?,?,?,?,?,?,?)", -1, &s, nil) == SQLITE_OK else { continue }
                bind(s, 1, day); bind(s, 2, g.title); bind(s, 3, g.intent); bind(s, 4, g.project); bind(s, 5, g.summary); bind(s, 6, GoldfishStore.jsonList(g.steps))
                bind(s, 7, GoldfishStore.jsonList(g.spanIDs.map(String.init))); bind(s, 8, GoldfishStore.jsonList(g.people)); sqlite3_bind_double(s, 9, Date().timeIntervalSince1970)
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

    // MARK: reads

    func spans(from: Double, to: Double) -> [GoldfishSpan] { spans(matching: "end >= \(from) AND start < \(to)") }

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
            q.sync {
                var s: OpaquePointer?
                if sqlite3_prepare_v2(db, "DELETE FROM span_entities WHERE span_id = ?", -1, &s, nil) == SQLITE_OK { sqlite3_bind_int64(s, 1, sp.id); sqlite3_step(s) }; fin(&s)
            }
            let keepLLM = sp.llmTouched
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
        // 4. orphans and stale goals
        let entBefore = count("entities")
        exec("DELETE FROM entity_links WHERE a NOT IN (SELECT id FROM entities) OR b NOT IN (SELECT id FROM entities)")
        exec("DELETE FROM entities WHERE id NOT IN (SELECT entity_id FROM span_entities) AND id NOT IN (SELECT a FROM entity_links) AND id NOT IN (SELECT b FROM entity_links)")
        exec("DELETE FROM entity_links WHERE a NOT IN (SELECT id FROM entities) OR b NOT IN (SELECT id FROM entities)")
        if vecOK { exec("DELETE FROM entity_vec WHERE entity_id NOT IN (SELECT id FROM entities)") }
        exec("DELETE FROM goals; DELETE FROM day_meta; UPDATE spans SET goal_id = 0")
        return "spans \(before) → \(before - merged) (\(merged) fragments merged) · entities \(entBefore) → \(count("entities"))"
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
    static let stop: Set<String> = ["the", "and", "for", "with", "this", "that", "from", "your", "you", "are", "was", "were", "has", "have", "not", "but", "all", "any",
                                    "can", "will", "into", "over", "then", "than", "when", "what", "which", "about", "after", "before", "also", "just", "like", "more", "most",
                                    "new", "one", "two", "our", "out", "per", "via", "www", "com", "http", "https", "file", "edit", "view", "help", "window", "tab", "tabs",
                                    "untitled", "search", "home", "back", "next", "page", "menu", "settings", "open", "close", "save", "true", "false", "null", "let", "var",
                                    "func", "return", "import", "self", "nil", "const", "function", "class", "struct", "print", "else", "case", "default", "public", "private"]

    /// The words that say what a screen is about: file names, #channels, branch-like paths, ticket ids, identifiers.
    static func keywords(title: String, text: [String], limit: Int = 12) -> [String] {
        var score: [String: Double] = [:]
        func add(_ w: String, _ weight: Double) {
            let k = w.lowercased()
            guard k.count >= 3, k.count <= 40, !stop.contains(k), k.rangeOfCharacter(from: .letters) != nil, !k.contains("[") else { return }
            score[k, default: 0] += weight
        }
        let patterns: [(String, Double)] = [
            (#"[\w.-]+\.(?:swift|py|js|ts|tsx|jsx|go|rs|rb|java|kt|md|json|yaml|yml|toml|sh|css|html|sql|c|h|cpp|m|mm)\b"#, 3),   // files
            (#"#[a-z][\w-]{2,}"#, 3),                                                                                            // #channel
            (#"\b(?:[a-z]+/){1,3}[\w.-]+"#, 2),                                                                                 // paths, branches
            (#"\b[A-Z]{2,6}-\d{1,5}\b"#, 3),                                                                                    // JIRA-123
            (#"\bPR\s?#?\d+\b|\b#\d{2,5}\b"#, 2),                                                                              // PR #42
            (#"\b[a-z]+(?:[A-Z][a-z]+)+\b"#, 1.5),                                                                              // camelCase
            (#"\b[a-z][\w-]{3,}\b"#, 0.5),                                                                                       // ordinary words
        ]
        let sources: [(String, Double)] = [(title, 3)] + text.prefix(30).enumerated().map { ($0.element, $0.offset < 6 ? 1.2 : 0.8) }
        for (src, w) in sources {
            for (pat, pw) in patterns {
                guard let re = DayMapParser.re(pat) else { continue }
                for m in re.matches(in: src, range: NSRange(src.startIndex..., in: src)) {
                    if let r = Range(m.range, in: src) { add(String(src[r]), w * pw) }
                }
            }
        }
        return score.sorted { $0.value > $1.value }.prefix(limit).map(\.key)
    }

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

    static func cosine(_ a: [Float], _ b: [Float]) -> Float {
        guard a.count == b.count, !a.isEmpty else { return 0 }
        var dot: Float = 0, na: Float = 0, nb: Float = 0
        for i in a.indices { dot += a[i] * b[i]; na += a[i] * a[i]; nb += b[i] * b[i] }
        return na > 0 && nb > 0 ? dot / (sqrt(na) * sqrt(nb)) : 0
    }
    /// Overlap of two keyword sets; two empty sets count as the same (nothing known either way, e.g. no Screen Recording).
    static func jaccard(_ a: [String], _ b: [String]) -> Double {
        let sa = Set(a), sb = Set(b); let u = sa.union(sb).count
        return u == 0 ? 1 : Double(sa.intersection(sb).count) / Double(u)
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
        return out.joined(separator: "\n")
    }
}
