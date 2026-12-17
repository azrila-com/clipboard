import CryptoKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

nonisolated struct Clip: Sendable {
    var text: String?
    var files: [String] = []
    var blobs: [String: Data] = [:]
}

nonisolated struct Draft: Sendable {
    static let thumbnail = "thumbnail"

    var kind: Kind
    var key: String
    var text: String?
    var files: [String] = []
    var blobs: [String: Data] = [:]
    var pixels: Pixels?
    var bytes: Int?
    var hasImageFile = false

    var formats: [String] {
        blobs.keys.filter { $0 != Draft.thumbnail }.sorted()
    }

    init?(_ clip: Clip) {
        if !clip.files.isEmpty {
            self.init(files: clip.files)
        } else if let text = clip.text {
            self.init(text: text, blobs: clip.blobs)
        } else if let image = clip.blobs.values.first {
            self.init(image: image)
        } else {
            return nil
        }
    }

    init(text: String, blobs: [String: Data] = [:]) {
        kind = Kind(classifying: text)
        key = Draft.key(text: text)
        self.text = text
        self.blobs = blobs
    }

    init(files: [String]) {
        kind = files.count == 1 ? .file : .files
        key = Draft.key("f", Data(files.joined(separator: "\n").utf8))
        self.files = files
        hasImageFile = files.contains { UTType(filenameExtension: ($0 as NSString).pathExtension)?.conforms(to: .image) == true }
    }

    init?(image: Data) {
        guard let source = CGImageSourceCreateWithData(image as CFData, nil),
              let type = CGImageSourceGetType(source) as String?,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int
        else { return nil }

        let isTIFF = type == UTType.tiff.identifier
        guard let stored = isTIFF ? Draft.png(from: source) : image else { return nil }

        kind = .image
        key = Draft.key("i", image)
        pixels = Pixels(width: width, height: height)
        bytes = stored.count
        blobs = [isTIFF ? UTType.png.identifier : type: stored]
        blobs[Draft.thumbnail] = Draft.scaled(source, to: 96).flatMap(Draft.png)
    }

    static func key(text: String) -> String {
        key("t", Data(text.utf8))
    }

    static func scaled(_ source: CGImageSource, to side: Int) -> CGImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: side,
        ]

        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    static func png(_ image: CGImage) -> Data? {
        encoded { CGImageDestinationAddImage($0, image, nil) }
    }

    private static func png(from source: CGImageSource) -> Data? {
        encoded { CGImageDestinationAddImageFromSource($0, source, 0, nil) }
    }

    private static func encoded(_ add: (CGImageDestination) -> Void) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return nil }

        add(destination)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }

    private static func key(_ prefix: String, _ data: Data) -> String {
        prefix + SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
