import AppBase
import AppKit
import QuickLookThumbnailing
import UniformTypeIdentifiers

final class PreviewView: NSView {
    private static let textLimit = 200_000
    private static let dates: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .medium
        formatter.doesRelativeDateFormatting = true
        return formatter
    }()

    private let history: History
    private let scroll = NSTextView.scrollableTextView()
    private let image = NSImageView()
    private let caption = NSTextField.label(size: 13, weight: .medium)
    private let detail = NSTextField.label(size: 12, color: .secondaryLabelColor)
    private let figure = NSStackView()
    private let info = InfoTable()
    private let images = NSCache<NSString, NSImage>()
    private var appIcons: [String: NSImage] = [:]
    private var shown: UUID?

    private var text: NSTextView { scroll.documentView as! NSTextView }

    init(history: History) {
        self.history = history
        super.init(frame: .zero)

        text.isEditable = false
        text.drawsBackground = false
        text.textContainerInset = NSSize(width: Style.padding, height: Style.padding - 4)
        text.textContainer?.lineFragmentPadding = 0
        scroll.drawsBackground = false

        image.imageScaling = .scaleProportionallyDown
        caption.alignment = .center
        detail.alignment = .center
        detail.maximumNumberOfLines = 3
        detail.lineBreakMode = .byTruncatingMiddle
        detail.cell?.wraps = true

        figure.orientation = .vertical
        figure.alignment = .centerX
        figure.spacing = 10
        figure.setViews([image, caption, detail], in: .center)

        addSubview(scroll)
        addSubview(figure)
        addSubview(info)
    }

    required init?(coder: NSCoder) { nil }

    override func layout() {
        super.layout()

        let tableHeight = info.height
        info.frame = NSRect(x: 16, y: 12, width: bounds.width - 32, height: tableHeight)

        let content = NSRect(x: 0, y: info.frame.maxY + 8, width: bounds.width, height: bounds.height - info.frame.maxY - 8)
        scroll.frame = content
        figure.frame = content.insetBy(dx: Style.padding, dy: Style.padding)
    }

    func show(_ entry: Entry?, query: String) {
        shown = entry?.id
        isHidden = entry == nil
        guard let entry else { return }

        info.items = facts(about: entry)
        needsLayout = true
        layoutSubtreeIfNeeded()

        switch entry.kind {
        case .text, .link, .email:
            showText(entry.text ?? "", query: query)

        case .color:
            let color = entry.text.flatMap { ColorValue($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
            showFigure(color.map { .swatch($0, size: NSSize(width: 180, height: 120), radius: 12) }, caption: entry.text ?? "")

        case .image:
            showFigure(images.object(forKey: entry.id.uuidString as NSString), caption: "")
            loadImage(of: entry)

        case .file:
            showFile(entry)

        case .files:
            showFigure(.stack(entry.files), caption: "\(entry.files.count) files", detail: entry.fileNames.joined(separator: ", "))
        }
    }

    private func showText(_ string: String, query: String) {
        let length = (string as NSString).length
        let isCut = length > PreviewView.textLimit
        let visible = isCut ? (string as NSString).substring(to: PreviewView.textLimit) + "\n…" : string

        let font = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)

        text.textStorage?.setAttributedString(visible.highlighted(query, font: font, lineSpacing: 3))
        text.scroll(.zero)
        scroll.isHidden = false
        figure.isHidden = true
    }

    private func showFigure(_ picture: NSImage?, caption title: String, detail note: String = "") {
        if let picture {
            let room = NSSize(width: figure.bounds.width, height: max(figure.bounds.height - (title.isEmpty ? 0 : 60), 40))
            let scale = min(1, room.width / picture.size.width, room.height / picture.size.height)
            picture.size = NSSize(width: picture.size.width * scale, height: picture.size.height * scale)
        }

        image.image = picture
        image.isHidden = picture == nil
        caption.stringValue = title
        caption.isHidden = title.isEmpty
        detail.stringValue = note
        detail.isHidden = note.isEmpty
        scroll.isHidden = true
        figure.isHidden = false
    }

    private func showFile(_ entry: Entry) {
        let path = entry.files[0]
        let url = URL(filePath: path)

        guard FileManager.default.fileExists(atPath: path) else {
            showFigure(.symbol("questionmark.folder", size: 40, weight: .light), caption: "File No Longer Exists", detail: "It was moved or deleted. Last known location:\n\(path)")
            return
        }

        if UTType(filenameExtension: url.pathExtension)?.conforms(to: .text) == true,
           let handle = try? FileHandle(forReadingFrom: url),
           let data = try? handle.read(upToCount: 100_000),
           let content = String(data: data, encoding: .utf8) {
            showText(content, query: "")
            return
        }

        showFigure(NSWorkspace.shared.icon(forFile: path).sized(96), caption: url.lastPathComponent)

        let id = entry.id
        let request = QLThumbnailGenerator.Request(fileAt: url, size: figure.bounds.size, scale: window?.backingScaleFactor ?? 2, representationTypes: .thumbnail)

        Task {
            guard let thumbnail = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request), shown == id else { return }
            showFigure(thumbnail.nsImage, caption: url.lastPathComponent)
        }
    }

    private func loadImage(of entry: Entry) {
        guard images.object(forKey: entry.id.uuidString as NSString) == nil, let type = entry.formats.first else { return }

        let id = entry.id
        let side = Int(max(figure.bounds.width, figure.bounds.height) * (window?.backingScaleFactor ?? 2))
        let points = figure.bounds.size

        Task {
            guard let data = await history.blob(id, type) else { return }

            let decoded = await Task.detached {
                CGImageSourceCreateWithData(data as CFData, nil).flatMap { Draft.scaled($0, to: side) }
            }.value
            guard let decoded else { return }

            let scale = min(1, points.width / CGFloat(decoded.width), points.height / CGFloat(decoded.height))
            let picture = NSImage(cgImage: decoded, size: NSSize(width: CGFloat(decoded.width) * scale, height: CGFloat(decoded.height) * scale))

            images.setObject(picture, forKey: id.uuidString as NSString)
            if shown == id { showFigure(picture, caption: "") }
        }
    }

    private func facts(about entry: Entry) -> [Info] {
        var facts = [
            Info(label: "Source", value: entry.source?.name ?? "Unknown", icon: entry.source?.bundleID.flatMap(appIcon)),
            Info(label: "Type", value: entry.kind.label),
        ]

        switch entry.kind {
        case .text:
            let text = entry.text ?? ""
            facts.append(Info(label: "Characters", value: text.utf16.count.formatted()))
            facts.append(Info(label: "Words", value: text.wordCount.formatted()))

        case .image:
            if let pixels = entry.pixels { facts.append(Info(label: "Dimensions", value: "\(pixels.width) × \(pixels.height)")) }
            if let bytes = entry.bytes { facts.append(Info(label: "Size", value: ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file))) }

        case .file:
            let url = URL(filePath: entry.files[0])
            let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isDirectoryKey])

            if values?.isDirectory == true { facts[1].value = "Folder" }
            facts.append(Info(label: "Path", value: (entry.files[0] as NSString).abbreviatingWithTildeInPath))
            if let size = values?.fileSize { facts.append(Info(label: "Size", value: ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file))) }

        case .files:
            facts.append(Info(label: "Count", value: "\(entry.files.count)"))

        case .link, .email, .color:
            break
        }

        if entry.copyCount > 1 {
            facts.append(Info(label: "Times copied", value: "\(entry.copyCount)"))
            facts.append(Info(label: "Last copied", value: PreviewView.dates.string(from: entry.lastCopied)))
            facts.append(Info(label: "First copied", value: PreviewView.dates.string(from: entry.firstCopied)))
        } else {
            facts.append(Info(label: "Copied", value: PreviewView.dates.string(from: entry.lastCopied)))
        }

        return facts
    }

    private func appIcon(_ bundleID: String) -> NSImage? {
        if let icon = appIcons[bundleID] { return icon }

        let icon = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID).map { NSWorkspace.shared.icon(forFile: $0.path) }
        appIcons[bundleID] = icon
        return icon
    }
}

extension NSImage {
    func sized(_ side: CGFloat) -> NSImage {
        let copy = copy() as! NSImage
        copy.size = NSSize(width: side, height: side)
        return copy
    }

    static func stack(_ paths: [String]) -> NSImage {
        let icons = paths.prefix(4).map { NSWorkspace.shared.icon(forFile: $0) }
        let step: CGFloat = 22

        return NSImage(size: NSSize(width: 96 + step * CGFloat(icons.count - 1), height: 96), flipped: false) { _ in
            for (index, icon) in icons.enumerated().reversed() {
                icon.draw(in: NSRect(x: step * CGFloat(index), y: 0, width: 96, height: 96))
            }
            return true
        }
    }
}

extension String {
    var wordCount: Int {
        var count = 0
        var isInWord = false

        for scalar in unicodeScalars {
            let isSpace = scalar.isASCII ? scalar == " " || (9...13).contains(scalar.value) : scalar.properties.isWhitespace
            if !isSpace && !isInWord { count += 1 }
            isInWord = !isSpace
        }

        return count
    }
}
