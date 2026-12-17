import Foundation

nonisolated enum Kind: String, Codable, Sendable {
    case text, link, email, color, image, file, files

    var label: String {
        switch self {
        case .text: "Text"
        case .link: "Link"
        case .email: "Email"
        case .color: "Color"
        case .image: "Image"
        case .file: "File"
        case .files: "Files"
        }
    }

    var isText: Bool {
        switch self {
        case .text, .link, .email, .color: true
        case .image, .file, .files: false
        }
    }
}

nonisolated struct Filter: OptionSet, Sendable, Hashable {
    let rawValue: Int

    static let text = Filter(rawValue: 1 << 0)
    static let image = Filter(rawValue: 1 << 1)
    static let file = Filter(rawValue: 1 << 2)
    static let link = Filter(rawValue: 1 << 3)
    static let email = Filter(rawValue: 1 << 4)
    static let color = Filter(rawValue: 1 << 5)

    static let menu: [Filter] = [[], .text, .image, .file, .link, .email, .color]

    var title: String {
        switch self {
        case .text: "Text Only"
        case .image: "Images Only"
        case .file: "Files Only"
        case .link: "Links Only"
        case .email: "Emails Only"
        case .color: "Colors Only"
        default: "All Types"
        }
    }

    var symbol: String {
        switch self {
        case .text: "text.alignleft"
        case .image: "photo"
        case .file: "doc"
        case .link: "link"
        case .email: "at"
        case .color: "paintpalette"
        default: "square.grid.2x2"
        }
    }
}

nonisolated struct Source: Codable, Sendable, Equatable {
    var bundleID: String?
    var name: String
}

nonisolated struct Pixels: Codable, Sendable, Equatable {
    var width: Int
    var height: Int
}

nonisolated struct Entry: Codable, Sendable, Identifiable {
    let id: UUID
    var revision = 0
    var kind: Kind
    var key: String
    var text: String?
    var files: [String] = []
    var formats: [String] = []
    var name: String?
    var source: Source?
    var firstCopied: Date
    var lastCopied: Date
    var copyCount = 1
    var pinOrder: Int?
    var order: Int
    var pixels: Pixels?
    var bytes: Int?
    var recognized: String?
    var hasImageFile = false
}

nonisolated extension Entry {
    var isPinned: Bool { pinOrder != nil }

    var filters: Filter {
        switch kind {
        case .text: .text
        case .link: .link
        case .email: [.email, .link]
        case .color: .color
        case .image: .image
        case .file, .files: hasImageFile ? [.file, .image] : .file
        }
    }

    var fileNames: [String] {
        files.map { ($0 as NSString).lastPathComponent }
    }

    var summary: String {
        switch kind {
        case .image: pixels.map { "Image (\($0.width)x\($0.height))" } ?? "Image"
        case .file, .files: fileNames.joined(separator: ", ")
        case .text, .link, .email, .color: (text ?? "").summarized
        }
    }

    var title: String { name ?? summary }

    var searchable: String {
        ([name, text, recognized].compactMap(\.self) + fileNames).joined(separator: "\n")
    }
}

nonisolated extension String {
    var summarized: String {
        prefix(400).split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    var folded: String {
        folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }
}
