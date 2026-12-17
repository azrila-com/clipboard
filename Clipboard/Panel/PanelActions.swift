import AppKit
import Quartz
import UniformTypeIdentifiers

enum Delivery {
    case paste, copy
}

extension PanelController {
    var canPaste: Bool { target != nil && AXIsProcessTrusted() }
    var pastesFirst: Bool { canPaste && Settings.pastesByDefault }

    func runPrimary() {
        guard let entry = selected else { return }
        deliver(entry.id, pastesFirst ? .paste : .copy)
    }

    func runPrimary(at index: Int) {
        let ids = list.entries
        guard ids.indices.contains(index) else { return }

        deliver(ids[index], pastesFirst ? .paste : .copy)
    }

    func openActions() {
        guard let entry = selected else { return }
        menu.open(Page(title: history.title(of: entry.id), sections: commands(for: entry)), anchor: .bottom)
    }

    func openFilters() {
        let options = Filter.menu.map { option in
            Command(title: option.title, symbol: option.symbol, detail: option == filter ? "✓" : nil) { [unowned self] in
                filter = option
                Settings.filter = option
                refresh()
            }
        }

        menu.open(Page(placeholder: "Filter by type…", sections: [options]), anchor: .top, width: 220)
    }

    func commands(for entry: Entry) -> [[Command]] {
        let id = entry.id
        let side: Delivery = canPaste ? .paste : .copy
        let verb = canPaste ? "Paste" : "Copy"
        let first: Delivery = pastesFirst ? .paste : .copy

        var paste = Command(title: "Paste to \(target?.name ?? "App")", symbol: "doc.on.clipboard") { [unowned self] in deliver(id, .paste) }
        var copy = Command(title: "Copy to Clipboard", symbol: "doc.on.doc") { [unowned self] in deliver(id, .copy) }
        let keep = Command(title: "\(pastesFirst ? "Paste" : "Copy") and Keep Window Open", symbol: "macwindow", keys: Keys("↵", .option)) { [unowned self] in
            deliver(id, first, keepsOpen: true)
        }
        let allow = Command(title: "Allow Pasting into Apps…", symbol: "hand.raised") {
            AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        }

        var main: [Command]

        if pastesFirst {
            paste.keys = Keys("↵")
            copy.keys = Keys("↵", .command)
            main = [paste, copy, keep]
        } else {
            copy.keys = Keys("↵")
            paste.keys = Keys("↵", .command)
            main = canPaste ? [copy, paste, keep] : target == nil ? [copy, keep] : [copy, allow, keep]
        }

        if entry.kind.isText, !entry.formats.isEmpty {
            main.append(Command(title: "\(verb) as…", symbol: "textformat", keys: Keys("↵", [.option, .command]), page: { [unowned self] in
                Page(title: "\(verb) as…", placeholder: "Search formats…", sections: [formats(of: entry, side)])
            }))
            main.append(Command(title: "\(verb) as Plain Text", symbol: "text.alignleft", keys: Keys("↵", [.control, .command])) { [unowned self] in
                deliver(id, side, format: .plain)
            })
        }

        if entry.kind.isText {
            main.append(Command(title: "Edit", symbol: "square.and.pencil", keys: Keys("e", .command)) { [unowned self] in openEditor(for: entry) })
        }

        main.append(Command(title: "Rename Entry…", symbol: "character.cursor.ibeam", keys: Keys("e", [.shift, .command])) { [unowned self] in
            beginRename(entry)
        })
        main.append(Command(title: entry.isPinned ? "Unpin Entry" : "Pin Entry", symbol: entry.isPinned ? "pin.slash" : "pin", keys: Keys(".", .command)) { [unowned self] in
            history.setPinned(!entry.isPinned, for: id)
            footer.flash(entry.isPinned ? "Unpinned" : "Pinned")
        })

        main += contentCommands(for: entry)

        let isAvailable = entry.files.isEmpty || entry.files.contains { FileManager.default.fileExists(atPath: $0) }

        if isAvailable, entry.kind != .files {
            main.append(Command(title: "Save as File…", symbol: "square.and.arrow.down", keys: Keys("s", [.option, .shift, .command])) { [unowned self] in
                save(entry)
            })
        }

        if isAvailable {
            main.append(Command(title: "Share…", symbol: "square.and.arrow.up") { [unowned self] in share(entry) })
        }

        let danger = [
            Command(title: "Delete Entry", symbol: "trash", keys: Keys("x", .control), isDestructive: true) { [unowned self] in
                history.delete([id])
                footer.flash("Entry deleted")
            },
            Command(title: "Delete Recent Entries…", symbol: "clock.arrow.circlepath", keys: Keys("x", [.shift, .command]), isDestructive: true, page: { [unowned self] in
                deleteRecentPage
            }),
            Command(title: "Delete All Entries", symbol: "xmark.bin", keys: Keys("x", [.control, .shift]), isDestructive: true, page: { [unowned self] in
                deleteAllPage
            }),
        ]

        return [main, danger]
    }

    private func contentCommands(for entry: Entry) -> [Command] {
        let id = entry.id
        let files = entry.files.filter { FileManager.default.fileExists(atPath: $0) }.map { URL(filePath: $0) }

        switch entry.kind {
        case .link:
            guard let url = entry.text.flatMap({ URL(string: $0.trimmingCharacters(in: .whitespacesAndNewlines)) }) else { return [] }

            return [Command(title: "Open in Browser", symbol: "safari", keys: Keys("o", .command)) { [unowned self] in
                NSWorkspace.shared.open(url)
                close()
            }]

        case .color:
            guard let color = entry.text.flatMap({ ColorValue($0.trimmingCharacters(in: .whitespacesAndNewlines)) }) else { return [] }

            return [Command(title: "Copy Color as…", symbol: "eyedropper", keys: Keys("c", [.option, .command]), page: { [unowned self] in
                Page(title: "Copy Color as…", placeholder: "Search formats…", sections: [color.formats.map { format in
                    Command(title: format.name, image: .swatch(color, size: NSSize(width: 16, height: 16), radius: 4), detail: format.value) { [unowned self] in
                        copyDerived(format.value, from: entry, status: "Copied \(format.value)")
                    }
                }])
            })]

        case .image:
            return [
                Command(title: "Copy Text from Image", symbol: "text.viewfinder", keys: Keys("c", [.option, .command])) { [unowned self] in
                    copyText(from: id)
                },
                Command(title: "Copy Text from QR Code", symbol: "qrcode.viewfinder", keys: Keys("c", [.option, .shift, .command])) { [unowned self] in
                    copyCode(from: id)
                },
            ]

        case .file, .files:
            guard !files.isEmpty else { return [] }

            let open = Command(title: "Open With…", symbol: "arrow.up.forward.app", keys: Keys("o", .command), page: { [unowned self] in
                Page(title: "Open With…", placeholder: "Search apps…", sections: [NSWorkspace.shared.urlsForApplications(toOpen: files[0]).map { app in
                    Command(title: app.deletingPathExtension().lastPathComponent, image: NSWorkspace.shared.icon(forFile: app.path)) { [unowned self] in
                        NSWorkspace.shared.open(files, withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
                        close()
                    }
                }])
            })

            return [
                open,
                Command(title: "Show in Finder", symbol: "folder", keys: Keys("o", [.shift, .command])) { [unowned self] in
                    NSWorkspace.shared.activateFileViewerSelecting(files)
                    close()
                },
                Command(title: "Quick Look", symbol: "eye", keys: Keys("y", .command)) { [unowned self] in
                    panel.previewItems = files
                    isHolding = true
                    QLPreviewPanel.shared().makeKeyAndOrderFront(nil)
                },
            ]

        case .text, .email:
            return []
        }
    }

    private func formats(of entry: Entry, _ delivery: Delivery) -> [Command] {
        let names = [UTType.rtf.identifier: "Rich Text (RTF)", UTType.html.identifier: "HTML"]
        let plain = Command(title: "Plain Text", symbol: "text.alignleft") { [unowned self] in deliver(entry.id, delivery, format: .plain) }

        return [plain] + entry.formats.map { type in
            Command(title: names[type] ?? type, symbol: "textformat", detail: type) { [unowned self] in
                deliver(entry.id, delivery, format: .only(type))
            }
        }
    }

    private var deleteRecentPage: Page {
        let ranges: [(String, TimeInterval)] = [
            ("Last 5 Minutes", 300), ("Last 15 Minutes", 900), ("Last 30 Minutes", 1800), ("Last Hour", 3600), ("Last 24 Hours", 86400),
        ]

        return Page(title: "Delete Recent Entries", placeholder: "Search ranges…", sections: [ranges.map { title, interval in
            Command(title: title, symbol: "clock", detail: counted(history.copied(within: interval).count), isDestructive: true) { [unowned self] in
                let ids = history.copied(within: interval)
                history.delete(ids)
                footer.flash("\(counted(ids.count)) deleted")
            }
        }])
    }

    private var deleteAllPage: Page {
        let (recent, pinned) = (history.recent.count, history.pinned.count)

        let unpinned = Command(title: "Delete \(counted(recent))", symbol: "trash", detail: pinned > 0 ? "Keeps \(pinned) pinned" : nil, isDestructive: true) { [unowned self] in
            history.delete(history.recent)
            footer.flash("\(counted(recent)) deleted")
        }
        let everything = Command(title: "Include pinned entries", symbol: "pin.slash", detail: "Deletes all \(recent + pinned)", isDestructive: true) { [unowned self] in
            history.delete(history.recent + history.pinned)
            footer.flash("\(counted(recent + pinned)) deleted")
        }

        return Page(title: "Delete All Entries", placeholder: "Choose what to delete…", sections: [pinned > 0 ? [unpinned, everything] : [unpinned]])
    }

    private func counted(_ count: Int) -> String {
        count == 1 ? "1 entry" : "\(count) entries"
    }
}

extension PanelController {
    func deliver(_ id: UUID, _ delivery: Delivery, format: Format = .standard, keepsOpen: Bool = false, skipsMissing: Bool = false) {
        guard !isBusy, let entry = history[id] else { return }

        let present = entry.files.filter { FileManager.default.fileExists(atPath: $0) }

        if !entry.files.isEmpty {
            guard !present.isEmpty else { return footer.flash("File No Longer Exists") }

            if let locked = present.first(where: { !FileManager.default.isReadableFile(atPath: $0) }) {
                return footer.flash("No permission to read \((locked as NSString).lastPathComponent)")
            }

            if present.count < entry.files.count, !skipsMissing {
                let missing = entry.files.filter { !present.contains($0) }.map { ($0 as NSString).lastPathComponent }
                let verb = delivery == .paste ? "Paste" : "Copy"

                return menu.open(Page(title: "Missing: \(missing.joined(separator: ", "))", placeholder: "Choose…", sections: [[
                    Command(title: "\(verb) \(present.count) Available \(present.count == 1 ? "File" : "Files")", symbol: "doc.on.doc") { [unowned self] in
                        deliver(id, delivery, keepsOpen: keepsOpen, skipsMissing: true)
                    },
                ]]), anchor: .bottom)
            }
        }

        isBusy = true

        Task {
            defer { isBusy = false }

            guard let objects = await history.objects(for: entry, format) else {
                return footer.flash("This content is not available")
            }

            switch delivery {
            case .copy: copy(objects, entry, keepsOpen)
            case .paste: await paste(objects, entry, keepsOpen)
            }
        }
    }

    private func copy(_ objects: [NSPasteboardWriting], _ entry: Entry, _ keepsOpen: Bool) {
        paster.write(objects, source: entry.source)
        if Settings.updatesHistory { history.used(entry.id) }

        guard !keepsOpen else { return footer.flash("Copied") }

        close()
        HUD.show("Copied to Clipboard")
    }

    private func paste(_ objects: [NSPasteboardWriting], _ entry: Entry, _ keepsOpen: Bool) async {
        guard let target else { return }

        isHolding = true
        panel.orderOut(nil)
        if keepsOpen { panel.orderFrontRegardless() }

        guard await paster.paste(objects, source: entry.source, into: target) else {
            self.target = nil
            panel.makeKeyAndOrderFront(nil)
            isHolding = false

            updateFooter()
            return footer.flash("\(target.name) is not available. Press ↵ to copy.")
        }

        if Settings.updatesHistory { history.used(entry.id) }

        if keepsOpen {
            try? await Task.sleep(for: .milliseconds(150))
            panel.makeKeyAndOrderFront(nil)
        }

        isHolding = false
    }

    func copyDerived(_ text: String, from entry: Entry, status: String) {
        paster.write([text as NSString], source: entry.source)

        if Settings.isEnabled, !Settings.disabledApps.contains(entry.source?.bundleID ?? "") {
            history.record(Draft(text: text), source: entry.source)
        }

        close()
        HUD.show(status)
    }

    private func copyText(from id: UUID) {
        guard let entry = history[id], let type = entry.formats.first else { return }

        if let known = entry.recognized {
            return known.isEmpty ? footer.flash("No text found in this image") : copyDerived(known, from: entry, status: "Copied text from image")
        }

        let count = paster.changeCount
        footer.flash("Recognizing text…")

        Task {
            guard let image = await history.blob(id, type) else { return }

            let text = await Recognizer.text(in: image)
            history.setRecognized(text, for: id, revision: entry.revision)

            guard paster.changeCount == count else { return footer.flash("The clipboard changed. Text was not copied.") }
            guard !text.isEmpty else { return footer.flash("No text found in this image") }

            copyDerived(text, from: entry, status: "Copied text from image")
        }
    }

    private func copyCode(from id: UUID) {
        guard let entry = history[id], let type = entry.formats.first else { return }

        let count = paster.changeCount
        footer.flash("Decoding QR code…")

        Task {
            guard let image = await history.blob(id, type) else { return }

            let codes = await Recognizer.codes(in: image)

            guard paster.changeCount == count else { return footer.flash("The clipboard changed. Code was not copied.") }
            guard !codes.isEmpty else { return footer.flash("No QR code found in this image") }
            guard codes.count > 1 else { return copyDerived(codes[0], from: entry, status: "Copied text from QR code") }

            menu.open(Page(title: "Copy Text from QR Code", placeholder: "Search codes…", sections: [codes.map { code in
                Command(title: code.summarized, symbol: "qrcode") { [self] in
                    copyDerived(code, from: entry, status: "Copied text from QR code")
                }
            }]), anchor: .bottom)
        }
    }
}

extension PanelController {
    func openEditor(for entry: Entry) {
        editing = entry.id
        header.heading = "Content"
        browser.isHidden = true
        editor.open(entry.text ?? "")

        updateFooter()
        if !entry.formats.isEmpty { footer.flash("Saving keeps plain text only") }
    }

    func saveEdit() {
        guard let id = editing, !editor.text.isEmpty else { return }

        let isDirty = editor.isDirty
        let text = editor.text
        leaveEditor()

        guard isDirty else { return }

        history.edit(id, text: text)
        footer.flash("Entry saved")
    }

    func cancelEdit() {
        guard !editor.isDirty || isDiscarding else {
            isDiscarding = true
            return footer.flash("Unsaved changes. Press esc again to discard.")
        }

        leaveEditor()
    }

    func leaveEditor() {
        guard editor.isOpen else { return }

        editing = nil
        isDiscarding = false
        editor.close()
        browser.isHidden = false
        header.heading = nil
        header.focus()
        updateFooter()
    }

    func beginRename(_ entry: Entry) {
        renaming = entry.id
        footer.beginRename(entry.title)
    }

    func commitRename() {
        guard let id = renaming, let entry = history[id] else { return cancelRename() }

        let name = footer.endRename()
        renaming = nil
        header.focus()

        history.rename(id, to: name == entry.summary ? "" : name)
        footer.flash("Entry renamed")
    }

    func cancelRename() {
        guard footer.isRenaming else { return }

        _ = footer.endRename()
        renaming = nil
        header.focus()
    }

    private func save(_ entry: Entry) {
        Task {
            let name = (entry.name ?? entry.summary).prefix(40).replacing(/[\/:]/, with: "-").trimmingCharacters(in: .whitespaces)
            let dialog = NSSavePanel()
            var content: Data?

            switch entry.kind {
            case .image:
                let stored = await history.blob(entry.id, entry.formats.first ?? "")
                content = stored.flatMap { NSBitmapImageRep(data: $0)?.representation(using: .png, properties: [:]) }
                dialog.allowedContentTypes = [.png]
                dialog.nameFieldStringValue = entry.name ?? "image-\(entry.pixels?.width ?? 0)x\(entry.pixels?.height ?? 0)"
            case .file:
                dialog.nameFieldStringValue = entry.fileNames[0]
            default:
                content = Data((entry.text ?? "").utf8)
                dialog.allowedContentTypes = [.plainText]
                dialog.nameFieldStringValue = name.isEmpty ? "clipboard" : name
            }

            isHolding = true
            panel.orderOut(nil)
            NSApp.activate()

            let isConfirmed = dialog.runModal() == .OK

            panel.makeKeyAndOrderFront(nil)
            isHolding = false

            guard isConfirmed, let url = dialog.url else { return }

            do {
                if let content {
                    try content.write(to: url, options: .atomic)
                } else {
                    try? FileManager.default.removeItem(at: url)
                    try FileManager.default.copyItem(at: URL(filePath: entry.files[0]), to: url)
                }
                footer.flash("Saved \(url.lastPathComponent)")
            } catch {
                footer.flash("Could not save. \(error.localizedDescription)")
            }
        }
    }

    private func share(_ entry: Entry) {
        Task {
            let items: [Any]

            switch entry.kind {
            case .image:
                items = [await history.blob(entry.id, entry.formats.first ?? "").flatMap(NSImage.init(data:))].compactMap(\.self)
            case .file, .files:
                items = entry.files.filter { FileManager.default.fileExists(atPath: $0) }.map { URL(filePath: $0) }
            case .link:
                items = [entry.text.flatMap(URL.init(string:)) as Any? ?? entry.text ?? ""]
            case .text, .email, .color:
                items = [entry.text ?? ""]
            }

            guard !items.isEmpty else { return footer.flash("This content is not available") }

            NSSharingServicePicker(items: items).show(relativeTo: footer.actions.bounds, of: footer.actions, preferredEdge: .maxY)
        }
    }
}
