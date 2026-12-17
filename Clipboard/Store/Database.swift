import Foundation
import SQLite3

nonisolated enum Bind {
    case text(String)
    case blob(Data)
}

nonisolated struct DatabaseError: LocalizedError {
    let errorDescription: String?
}

nonisolated final class Database {
    private var handle: OpaquePointer?
    private let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    init(url: URL) throws {
        guard sqlite3_open(url.path, &handle) == SQLITE_OK else { throw failure }

        try execute("""
            PRAGMA auto_vacuum = FULL;
            PRAGMA journal_mode = WAL;
            PRAGMA foreign_keys = ON;
            CREATE TABLE IF NOT EXISTS entry (id TEXT PRIMARY KEY, meta BLOB NOT NULL);
            CREATE TABLE IF NOT EXISTS blob (
                entry TEXT NOT NULL REFERENCES entry(id) ON DELETE CASCADE,
                type TEXT NOT NULL,
                data BLOB NOT NULL,
                PRIMARY KEY (entry, type)
            );
            """)
    }

    deinit {
        sqlite3_close(handle)
    }

    func execute(_ sql: String) throws {
        guard sqlite3_exec(handle, sql, nil, nil, nil) == SQLITE_OK else { throw failure }
    }

    func transaction(_ body: () throws -> Void) throws {
        try execute("BEGIN IMMEDIATE")

        do {
            try body()
            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    func run(_ sql: String, _ binds: Bind...) throws {
        try query(sql, binds) { _ in }
    }

    func query(_ sql: String, _ binds: [Bind] = [], row: (Row) throws -> Void) throws {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK else { throw failure }
        defer { sqlite3_finalize(statement) }

        for (offset, bind) in binds.enumerated() {
            let index = Int32(offset + 1)

            switch bind {
            case .text(let text):
                sqlite3_bind_text(statement, index, text, -1, transient)
            case .blob(let data):
                _ = data.withUnsafeBytes { sqlite3_bind_blob(statement, index, $0.baseAddress, Int32($0.count), transient) }
            }
        }

        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW: try row(Row(statement: statement))
            case SQLITE_DONE: return
            default: throw failure
            }
        }
    }

    private var failure: DatabaseError {
        DatabaseError(errorDescription: String(cString: sqlite3_errmsg(handle)))
    }
}

nonisolated extension Database {
    struct Row {
        fileprivate let statement: OpaquePointer?

        func text(_ column: Int32) -> String {
            String(cString: sqlite3_column_text(statement, column))
        }

        func blob(_ column: Int32) -> Data {
            Data(bytes: sqlite3_column_blob(statement, column), count: Int(sqlite3_column_bytes(statement, column)))
        }
    }
}
