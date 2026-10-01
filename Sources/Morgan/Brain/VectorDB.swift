import Foundation
import SQLite3
import CSQLiteVec

/// The embedded vector database: sqlite-vec compiled into Morgan (core mode) and attached to each SQLite connection, so
/// the day map's tables can hold embeddings and answer `MATCH` nearest-neighbour queries. No server, no Python.
enum VectorDB {
    static let dimension = 512

    /// Attach the vector engine to an open connection. False if SQLite refused it (the store then keeps blobs only).
    @discardableResult
    static func attach(_ db: OpaquePointer?) -> Bool { sqlite3_vec_init(db, nil, nil) == SQLITE_OK }

    /// A vector as sqlite-vec expects it: exactly `dimension` float32s.
    static func fit(_ v: [Float]) -> [Float] {
        if v.count == dimension { return v }
        if v.count > dimension { return Array(v.prefix(dimension)) }
        return v + [Float](repeating: 0, count: dimension - v.count)
    }

    static func selfTest() -> String {
        var db: OpaquePointer?
        guard sqlite3_open(":memory:", &db) == SQLITE_OK else { return "sqlite: open failed" }
        defer { sqlite3_close(db) }
        guard attach(db) else { return "sqlite-vec: init failed: \(String(cString: sqlite3_errmsg(db)))" }
        var out = ""
        var s: OpaquePointer?
        if sqlite3_prepare_v2(db, "SELECT vec_version()", -1, &s, nil) == SQLITE_OK, sqlite3_step(s) == SQLITE_ROW { out += "sqlite-vec \(String(cString: sqlite3_column_text(s, 0)))" }
        else { out += "vec_version() failed: \(String(cString: sqlite3_errmsg(db)))" }
        sqlite3_finalize(s)
        sqlite3_exec(db, "CREATE VIRTUAL TABLE t USING vec0(id INTEGER PRIMARY KEY, v float[3])", nil, nil, nil)
        sqlite3_exec(db, "INSERT INTO t(id, v) VALUES (1, '[1,0,0]'), (2, '[0,1,0]'), (3, '[0.9,0.1,0]')", nil, nil, nil)
        if sqlite3_prepare_v2(db, "SELECT id, distance FROM t WHERE v MATCH '[1,0,0]' AND k = 3 ORDER BY distance", -1, &s, nil) == SQLITE_OK {
            var rows: [String] = []
            while sqlite3_step(s) == SQLITE_ROW { rows.append("\(sqlite3_column_int(s, 0)):\(String(format: "%.2f", sqlite3_column_double(s, 1)))") }
            out += " · knn(1,0,0) → " + rows.joined(separator: " ")
        } else { out += " · knn failed: \(String(cString: sqlite3_errmsg(db)))" }
        sqlite3_finalize(s)
        return out
    }
}
