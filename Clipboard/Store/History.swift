import Foundation

nonisolated final class Record: Sendable {
    let entry: Entry
    let title: String
    let index: ContiguousArray<UInt8>

    init(_ entry: Entry) {
        self.entry = entry
        title = entry.title
        index = ContiguousArray(entry.searchable.folded.utf8)
    }
}

final class History {
    private let storage: Storage
    private var records: [UUID: Record] = [:]
    private var keys: [String: UUID] = [:]
    private var counter = 0

    private(set) var isReady = false
    private(set) var pinned: [UUID] = []
    private(set) var recent: [UUID] = []
    var onChange: (() -> Void)?

    init(storage: Storage) {
        self.storage = storage
    }

    var count: Int { records.count }

    var chronological: [UUID] {
        records.values.map(\.entry).sorted { ($0.lastCopied, $0.order) > ($1.lastCopied, $1.order) }.map(\.id)
    }

    subscript(id: UUID) -> Entry? {
        records[id]?.entry
    }

    func title(of id: UUID) -> String {
        records[id]?.title ?? ""
    }

    func lastCopied(_ id: UUID) -> Date? {
        records[id]?.entry.lastCopied
    }

    func load() async throws {
        let entries = try await storage.load()
        let loaded = await Task.detached { entries.map(Record.init) }.value

        for record in loaded {
            records[record.entry.id] = record
            keys[record.entry.key] = record.entry.id
        }

        counter = entries.map(\.order).max() ?? 0
        isReady = true
        changed()
        expire()
    }

    func search(_ query: String, filter: Filter) -> (pinned: [UUID], recent: [UUID]) {
        let needle = ContiguousArray(query.folded.utf8)

        func matches(_ id: UUID) -> Bool {
            guard let record = records[id] else { return false }
            return record.entry.filters.isSuperset(of: filter) && record.index.includes(needle)
        }

        return (pinned.filter(matches), recent.filter(matches))
    }

    func blob(_ id: UUID, _ type: String) async -> Data? {
        await storage.blob(id, type)
    }

    @discardableResult
    func record(_ draft: Draft, source: Source?, at date: Date = .now) -> UUID {
        counter += 1

        if let id = keys[draft.key], var entry = self[id] {
            entry.copyCount += 1
            entry.lastCopied = date
            entry.order = counter
            entry.source = source ?? entry.source

            if entry.kind.isText {
                entry.formats = draft.formats
                put(entry, blobs: draft.blobs)
            } else {
                put(entry)
            }

            changed()
            return id
        }

        let entry = Entry(
            id: UUID(),
            kind: draft.kind,
            key: draft.key,
            text: draft.text,
            files: draft.files,
            formats: draft.formats,
            source: source,
            firstCopied: date,
            lastCopied: date,
            order: counter,
            pixels: draft.pixels,
            bytes: draft.bytes,
            hasImageFile: draft.hasImageFile
        )

        put(entry, blobs: draft.blobs)
        changed()
        return entry.id
    }

    func used(_ id: UUID, at date: Date = .now) {
        guard var entry = self[id] else { return }

        counter += 1
        entry.copyCount += 1
        entry.lastCopied = date
        entry.order = counter

        put(entry)
        changed()
    }

    func setPinned(_ isPinned: Bool, for id: UUID) {
        guard var entry = self[id] else { return }

        entry.pinOrder = isPinned ? (pinned.compactMap { self[$0]?.pinOrder }.max() ?? 0) + 1 : nil

        put(entry)
        changed()
    }

    func rename(_ id: UUID, to name: String) {
        guard var entry = self[id] else { return }

        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        entry.name = name.isEmpty ? nil : name

        put(entry)
        changed()
    }

    func edit(_ id: UUID, text: String) {
        guard var entry = self[id] else { return }

        let key = Draft.key(text: text)
        keys[entry.key] = nil

        if let other = keys[key], let duplicate = self[other] {
            entry.firstCopied = min(entry.firstCopied, duplicate.firstCopied)
            entry.lastCopied = max(entry.lastCopied, duplicate.lastCopied)
            entry.order = max(entry.order, duplicate.order)
            entry.copyCount += duplicate.copyCount
            entry.pinOrder = entry.pinOrder ?? duplicate.pinOrder

            records[other] = nil
            storage.delete([other])
        }

        entry.kind = entry.kind == Kind(classifying: text) ? entry.kind : .text
        entry.key = key
        entry.text = text
        entry.formats = []
        entry.revision += 1

        put(entry, blobs: [:])
        changed()
    }

    func setRecognized(_ text: String, for id: UUID, revision: Int) {
        guard var entry = self[id], entry.revision == revision else { return }

        entry.recognized = text

        put(entry)
        changed()
    }

    func delete(_ ids: [UUID]) {
        for id in ids {
            guard let record = records.removeValue(forKey: id) else { continue }
            keys[record.entry.key] = nil
        }

        storage.delete(ids)
        changed()
    }

    func copied(within interval: TimeInterval, of now: Date = .now) -> [UUID] {
        recent.filter { self[$0].map { now.timeIntervalSince($0.lastCopied) <= interval } ?? false }
    }

    func expiring(with retention: Retention, at now: Date = .now) -> [UUID] {
        recent.filter { self[$0].flatMap { retention.expiry(of: $0.lastCopied) }.map { $0 <= now } ?? false }
    }

    func expire() {
        let expired = expiring(with: Settings.retention)
        guard !expired.isEmpty else { return }

        delete(expired)
    }

    private func put(_ entry: Entry, blobs: [String: Data]? = nil) {
        records[entry.id] = Record(entry)
        keys[entry.key] = entry.id
        storage.save(entry, blobs: blobs)
    }

    private func changed() {
        let entries = records.values.map(\.entry)

        pinned = entries.filter(\.isPinned).sorted { $0.pinOrder! < $1.pinOrder! }.map(\.id)
        recent = entries.filter { !$0.isPinned }
            .sorted { ($0.lastCopied, $0.order) > ($1.lastCopied, $1.order) }
            .map(\.id)

        onChange?()
    }
}

nonisolated extension ContiguousArray<UInt8> {
    func includes(_ needle: ContiguousArray<UInt8>) -> Bool {
        guard !needle.isEmpty else { return true }
        guard count >= needle.count else { return false }

        return withUnsafeBytes { haystack in
            needle.withUnsafeBytes { memmem(haystack.baseAddress, haystack.count, $0.baseAddress, $0.count) != nil }
        }
    }
}
