import Foundation

nonisolated extension Kind {
    init(classifying text: String) {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)

        if ColorValue(value) != nil {
            self = .color
        } else if value.wholeMatch(of: /[^\s@]+@[^\s@.]+(\.[^\s@.]+)+/) != nil {
            self = .email
        } else if value.isWebLink {
            self = .link
        } else {
            self = .text
        }
    }
}

nonisolated extension String {
    var isWebLink: Bool {
        guard !contains(where: \.isWhitespace), let url = URL(string: self) else { return false }

        let scheme = url.scheme?.lowercased()
        return (scheme == "http" || scheme == "https") && url.host()?.isEmpty == false
    }
}
