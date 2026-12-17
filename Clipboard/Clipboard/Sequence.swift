import AppKit

final class Sequence {
    private let history: History
    private let paster: Paster
    private var ids: [UUID] = []
    private var index = 0
    private var newest: UUID?
    private var lastStep = Date.distantPast
    private var isBusy = false

    init(history: History, paster: Paster) {
        self.history = history
        self.paster = paster
    }

    func pasteNext() {
        guard !isBusy else { return }

        let current = history.chronological
        let isStale = Date().timeIntervalSince(lastStep) > Settings.sequenceTimeout || current.first != newest

        if ids.isEmpty || isStale {
            ids = current
            index = 0
            newest = current.first
        }

        guard !ids.isEmpty else { return HUD.show("No entries") }

        while index < ids.count, history[ids[index]] == nil {
            index += 1
        }

        guard index < ids.count, let entry = history[ids[index]] else {
            clear()
            return HUD.show("End of sequence")
        }

        guard AXIsProcessTrusted(), let target = Target.frontmost else {
            return HUD.show("Pasting needs Accessibility permission")
        }

        isBusy = true

        Task {
            defer { isBusy = false }

            guard let objects = await history.objects(for: entry, .rich), !objects.isEmpty,
                  await paster.paste(objects, source: entry.source, into: target)
            else { return HUD.show("Could not paste") }

            index += 1
            lastStep = Date()
        }
    }

    func reset() {
        clear()
        HUD.show("Paste sequence reset")
    }

    private func clear() {
        ids = []
        index = 0
        newest = nil
        lastStep = .distantPast
    }
}
