import Foundation
import SQLite3

enum FixtureError: Error { case sql(Int32), unexpected(ZoomReading, ZoomReading, UInt), changedFiles }

func checkReader() throws {
    let files = FileManager.default
    let root = URL(fileURLWithPath: files.currentDirectoryPath, isDirectory: true)
        .appendingPathComponent("build/zoom-fixture-" + UUID().uuidString, isDirectory: true)
    try files.createDirectory(at: root, withIntermediateDirectories: false)
    defer { try? files.removeItem(at: root) }
    let url = root.appendingPathComponent("zoom #1.sqlite")
    let reader = ZoomReader(url: url)
    func expect(_ expected: ZoomReading, line: UInt = #line) throws {
        let before = try files.contentsOfDirectory(atPath: root.path).sorted()
        let result = reader.read()
        guard result == expected else { throw FixtureError.unexpected(expected, result, line) }
        guard try files.contentsOfDirectory(atPath: root.path).sorted() == before else {
            throw FixtureError.changedFiles
        }
    }
    try expect(.unavailable)
    var db: OpaquePointer?
    let status = sqlite3_open(url.path, &db)
    defer { if let db { sqlite3_close(db) } }
    guard status == SQLITE_OK else { throw FixtureError.sql(status) }
    func run(_ statement: String) throws {
        let code = sqlite3_exec(db, statement, nil, nil, nil)
        guard code == SQLITE_OK else { throw FixtureError.sql(code) }
    }
    try expect(.unavailable)
    try run("CREATE TABLE settings (scope TEXT, key TEXT, value TEXT)")
    try run("INSERT INTO settings VALUES ('a','other','9')")
    try expect(.value(100))
    try run("INSERT INTO settings VALUES ('a','electron:window-zoom','1.6')")
    try expect(.value(160))
    try run("INSERT INTO settings VALUES ('b','electron:window-zoom','1.6')")
    try expect(.value(160))
    try run("UPDATE settings SET value = '1.2' WHERE scope = 'b'")
    try expect(.ambiguous)
    try run("DELETE FROM settings WHERE scope = 'b'")
    for raw in ["0", "-1", "NaN", "inf", "1e300", "oops", ""] {
        try run("UPDATE settings SET value = '\(raw)' WHERE key = 'electron:window-zoom'")
        try expect(.unavailable)
    }
    try run("BEGIN EXCLUSIVE; UPDATE settings SET value = '1.3'")
    try expect(.busy)
    try run("ROLLBACK; PRAGMA journal_mode=WAL")
    try run("UPDATE settings SET value = '1.75001' WHERE key = 'electron:window-zoom'")
    try expect(.value(175))
    try run("BEGIN; UPDATE settings SET value = '1.1' WHERE key = 'electron:window-zoom'")
    try expect(.value(175))
    try run("COMMIT")
    try expect(.value(110))
    let closed = sqlite3_close(db)
    guard closed == SQLITE_OK else { throw FixtureError.sql(closed) }
    db = nil
    try expect(.value(110))
}

try checkReader()
print("PASS: read-only zoom, defaults, ambiguity, malformed values, locks, live and closed WAL")
