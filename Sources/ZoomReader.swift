import Foundation
import SQLite3

enum ZoomReading: Equatable {
    case value(Int)
    case busy
    case unavailable
    case ambiguous
}

struct ZoomReader {
    private let url: URL

    init(url: URL? = nil) {
        if let url {
            self.url = url
            return
        }
        let home = FileManager.default.homeDirectoryForCurrentUser
        let folder: URL
        if let path = ProcessInfo.processInfo.environment["CODEX_HOME"], !path.isEmpty {
            folder = URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true)
        } else {
            folder = home.appendingPathComponent(".codex", isDirectory: true)
        }
        self.url = folder.appendingPathComponent(".codex-global-state.sqlite")
    }

    func read() -> ZoomReading {
        let files = FileManager.default
        guard url.isFileURL, files.isReadableFile(atPath: url.path) else { return .unavailable }
        let wal = files.fileExists(atPath: url.path + "-wal")
        let shm = files.fileExists(atPath: url.path + "-shm")
        guard wal == shm, !files.fileExists(atPath: url.path + "-journal") else { return .busy }

        // A live WAL requires normal SQLite locking. For a closed snapshot, prevent
        // SQLite from creating sidecars in an otherwise writable directory.
        let name = wal ? url.path : url.absoluteString + "?immutable=1"
        var db: OpaquePointer?
        let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_URI | SQLITE_OPEN_PRIVATECACHE
        let opened = sqlite3_open_v2(name, &db, flags, nil)
        defer { if let db { sqlite3_close(db) } }
        guard opened == SQLITE_OK, let db else { return failure(opened) }
        sqlite3_busy_timeout(db, 25)
        let sql = "SELECT DISTINCT [value] FROM [settings] WHERE [key] = 'electron:window-zoom' LIMIT 2"
        var query: OpaquePointer?
        let prepared = sqlite3_prepare_v2(db, sql, -1, &query, nil)
        defer { if let query { sqlite3_finalize(query) } }
        guard prepared == SQLITE_OK, let query else { return failure(prepared) }
        let first = sqlite3_step(query)
        if first == SQLITE_DONE { return .value(100) }
        guard first == SQLITE_ROW else { return failure(first) }
        guard let text = sqlite3_column_text(query, 0) else { return .unavailable }
        let raw = String(cString: text)
        guard raw.utf8.count == sqlite3_column_bytes(query, 0) else { return .unavailable }
        let next = sqlite3_step(query)
        if next == SQLITE_ROW { return .ambiguous }
        guard next == SQLITE_DONE else { return failure(next) }
        guard let scale = Double(raw), scale.isFinite, scale > 0,
              let percent = Int(exactly: (scale * 100).rounded()), percent > 0 else {
            return .unavailable
        }
        return .value(percent)
    }

    private func failure(_ code: Int32) -> ZoomReading {
        switch code & 0xff {
        case SQLITE_BUSY, SQLITE_LOCKED: return .busy
        default: return .unavailable
        }
    }
}
