import Foundation

nonisolated final class Storage: @unchecked Sendable {
    private let queue = DispatchQueue(label: "storage", qos: .userInitiated)
    private let onFailure: @Sendable (String) -> Void
    private var database: Database?
    private var vault: Vault?

    init(onFailure: @escaping @Sendable (String) -> Void) {
        self.onFailure = onFailure
    }

    func load() async throws -> [Entry] {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                continuation.resume(with: Result { try self.open() })
            }
        }
    }

    func save(_ entry: Entry, blobs: [String: Data]? = nil) {
        write { database, vault in
            let id = entry.id.uuidString
            let meta = try vault.seal(JSONEncoder().encode(entry))

            try database.transaction {
                try database.run(
                    "INSERT INTO entry (id, meta) VALUES (?, ?) ON CONFLICT (id) DO UPDATE SET meta = excluded.meta",
                    .text(id), .blob(meta)
                )

                guard let blobs else { return }

                try database.run("DELETE FROM blob WHERE entry = ?", .text(id))

                for (type, data) in blobs {
                    try database.run(
                        "INSERT INTO blob (entry, type, data) VALUES (?, ?, ?)",
                        .text(id), .text(type), .blob(vault.seal(data))
                    )
                }
            }
        }
    }

    func delete(_ ids: [UUID]) {
        write { database, _ in
            try database.transaction {
                for id in ids {
                    try database.run("DELETE FROM entry WHERE id = ?", .text(id.uuidString))
                }
            }
        }
    }

    func blob(_ id: UUID, _ type: String) async -> Data? {
        await withCheckedContinuation { continuation in
            queue.async {
                var data: Data?

                try? self.database?.query(
                    "SELECT data FROM blob WHERE entry = ? AND type = ?",
                    [.text(id.uuidString), .text(type)]
                ) { row in
                    data = try self.vault?.open(row.blob(0))
                }

                continuation.resume(returning: data)
            }
        }
    }

    private func open() throws -> [Entry] {
        let vault = try Vault()

        let folder = URL.applicationSupportDirectory.appending(path: Bundle.main.bundleIdentifier!)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let database = try Database(url: folder.appending(path: "history.db"))

        var entries: [Entry] = []
        var unreadable: [String] = []
        let decoder = JSONDecoder()

        try database.query("SELECT id, meta FROM entry") { row in
            if let entry = try? decoder.decode(Entry.self, from: vault.open(row.blob(1))) {
                entries.append(entry)
            } else {
                unreadable.append(row.text(0))
            }
        }

        for id in unreadable {
            try database.run("DELETE FROM entry WHERE id = ?", .text(id))
        }

        self.vault = vault
        self.database = database
        return entries
    }

    private func write(_ body: @escaping @Sendable (Database, Vault) throws -> Void) {
        queue.async {
            guard let database = self.database, let vault = self.vault else { return }

            do {
                try body(database, vault)
            } catch {
                self.onFailure(error.localizedDescription)
            }
        }
    }
}
