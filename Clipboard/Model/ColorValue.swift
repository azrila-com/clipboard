import Foundation

nonisolated struct ColorValue: Sendable, Equatable {
    var red: Double
    var green: Double
    var blue: Double
    var alpha: Double

    init(red: Double, green: Double, blue: Double, alpha: Double) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    init?(_ string: String) {
        let value = string.lowercased()

        if value.hasPrefix("#") {
            guard let color = ColorValue(hex: value.dropFirst()) else { return nil }
            self = color
            return
        }

        guard let match = value.wholeMatch(of: /(rgba?|hsla?)\((.+)\)/) else { return nil }

        let parts = match.2.split { $0 == "," || $0 == "/" || $0.isWhitespace }.map(String.init)
        let parsed = match.1.hasPrefix("rgb") ? ColorValue(rgb: parts) : ColorValue(hsl: parts)

        guard let parsed else { return nil }
        self = parsed
    }

    private init?(hex: Substring) {
        guard [3, 4, 6, 8].contains(hex.count), hex.allSatisfy({ $0.isASCII && $0.isHexDigit }) else { return nil }

        let digits = hex.count <= 4 ? hex.flatMap { [$0, $0] } : Array(hex)
        let channels = stride(from: 0, to: digits.count, by: 2).map {
            Double(UInt8(String(digits[$0...$0 + 1]), radix: 16)!) / 255
        }

        self.init(red: channels[0], green: channels[1], blue: channels[2], alpha: channels.count == 4 ? channels[3] : 1)
    }

    private init?(rgb parts: [String]) {
        guard parts.count == 3 || parts.count == 4,
              let red = Self.unit(parts[0], scale: 255),
              let green = Self.unit(parts[1], scale: 255),
              let blue = Self.unit(parts[2], scale: 255),
              let alpha = parts.count == 4 ? Self.unit(parts[3], scale: 1) : 1
        else { return nil }

        self.init(red: red, green: green, blue: blue, alpha: alpha)
    }

    private init?(hsl parts: [String]) {
        guard parts.count == 3 || parts.count == 4,
              let degrees = Double(parts[0].replacing("deg", with: "")), degrees.isFinite,
              parts[1].hasSuffix("%"), parts[2].hasSuffix("%"),
              let saturation = Self.unit(parts[1], scale: 100),
              let lightness = Self.unit(parts[2], scale: 100),
              let alpha = parts.count == 4 ? Self.unit(parts[3], scale: 1) : 1
        else { return nil }

        let hue = (degrees.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360) / 60
        let chroma = (1 - abs(2 * lightness - 1)) * saturation
        let second = chroma * (1 - abs(hue.truncatingRemainder(dividingBy: 2) - 1))
        let base = lightness - chroma / 2

        let (red, green, blue): (Double, Double, Double) = switch Int(hue) {
        case 0: (chroma, second, 0)
        case 1: (second, chroma, 0)
        case 2: (0, chroma, second)
        case 3: (0, second, chroma)
        case 4: (second, 0, chroma)
        default: (chroma, 0, second)
        }

        self.init(red: red + base, green: green + base, blue: blue + base, alpha: alpha)
    }

    private static func unit(_ token: String, scale: Double) -> Double? {
        let isPercent = token.hasSuffix("%")
        guard let number = Double(isPercent ? String(token.dropLast()) : token) else { return nil }

        let value = number / (isPercent ? 100 : scale)
        return (0...1).contains(value) ? value : nil
    }
}

nonisolated extension ColorValue {
    var formats: [(name: String, value: String)] {
        let (r, g, b) = (byte(red), byte(green), byte(blue))
        let hex = String(format: "#%02X%02X%02X", r, g, b)
        let (hue, saturation, lightness) = hsl
        let (whiteness, blackness) = (min(red, green, blue), 1 - max(red, green, blue))
        let lab = self.lab
        let oklab = self.oklab
        let a = number(alpha, 2)
        let slash = alpha < 1 ? " / \(percent(alpha))" : ""
        let h = "\(number(hue, 0))deg"

        return [
            ("Hex", hex),
            ("Hex with Alpha", hex + String(format: "%02X", byte(alpha))),
            ("RGBA", "rgba(\(r), \(g), \(b), \(a))"),
            ("RGBA (Percentage)", "rgba(\(percent(red)), \(percent(green)), \(percent(blue)), \(a))"),
            ("RGB (CSS4)", "rgb(\(r) \(g) \(b)\(slash))"),
            ("HSL", "hsl(\(h), \(percent(saturation)), \(percent(lightness)))"),
            ("HSL with Alpha", "hsla(\(h), \(percent(saturation)), \(percent(lightness)), \(a))"),
            ("HSL (CSS4)", "hsl(\(h) \(percent(saturation)) \(percent(lightness))\(slash))"),
            ("HWB", "hwb(\(h) \(percent(whiteness)) \(percent(blackness))\(slash))"),
            ("Lab", "lab(\(number(lab.l, 1))% \(number(lab.a, 1)) \(number(lab.b, 1))\(slash))"),
            ("LCH", "lch(\(number(lab.l, 1))% \(number(chroma(lab.a, lab.b), 1)) \(number(angle(lab.a, lab.b), 1))deg\(slash))"),
            ("Oklab", "oklab(\(number(oklab.l, 3)) \(number(oklab.a, 3)) \(number(oklab.b, 3))\(slash))"),
            ("Oklch", "oklch(\(number(oklab.l, 3)) \(number(chroma(oklab.a, oklab.b), 3)) \(number(angle(oklab.a, oklab.b), 1))deg\(slash))"),
            ("NSColor (macOS)", "NSColor(srgbRed: \(number(red, 3)), green: \(number(green, 3)), blue: \(number(blue, 3)), alpha: \(a))"),
            ("UIColor (iOS)", "UIColor(red: \(number(red, 3)), green: \(number(green, 3)), blue: \(number(blue, 3)), alpha: \(a))"),
        ]
    }

    private var hsl: (hue: Double, saturation: Double, lightness: Double) {
        let (high, low) = (max(red, green, blue), min(red, green, blue))
        let lightness = (high + low) / 2
        let delta = high - low

        guard delta > 0 else { return (0, 0, lightness) }

        let sector = switch high {
        case red: ((green - blue) / delta).truncatingRemainder(dividingBy: 6)
        case green: (blue - red) / delta + 2
        default: (red - green) / delta + 4
        }

        return ((sector * 60 + 360).truncatingRemainder(dividingBy: 360), delta / (1 - abs(2 * lightness - 1)), lightness)
    }

    private var linear: (r: Double, g: Double, b: Double) {
        func expand(_ channel: Double) -> Double {
            channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }

        return (expand(red), expand(green), expand(blue))
    }

    private var lab: (l: Double, a: Double, b: Double) {
        let (r, g, b) = linear

        let x65 = 0.4123907992659595 * r + 0.357584339383878 * g + 0.1804807884018343 * b
        let y65 = 0.21263900587151027 * r + 0.715168678767756 * g + 0.07219231536073371 * b
        let z65 = 0.01933081871559182 * r + 0.11919477979462598 * g + 0.9505321522496607 * b

        let x = 1.0479298208405488 * x65 + 0.022946793341019088 * y65 - 0.05019222954313557 * z65
        let y = 0.029627815688159344 * x65 + 0.990434484573249 * y65 - 0.01707382502938514 * z65
        let z = -0.009243058152591178 * x65 + 0.015055144896577895 * y65 + 0.7518742899580008 * z65

        func compress(_ value: Double) -> Double {
            value > 216.0 / 24389 ? cbrt(value) : (24389.0 / 27 * value + 16) / 116
        }

        let (fx, fy, fz) = (compress(x / 0.9642956764295677), compress(y), compress(z / 0.8251046025104602))
        return (116 * fy - 16, 500 * (fx - fy), 200 * (fy - fz))
    }

    private var oklab: (l: Double, a: Double, b: Double) {
        let (r, g, b) = linear

        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)

        return (
            0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
            1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
            0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
        )
    }

    private func chroma(_ a: Double, _ b: Double) -> Double {
        (a * a + b * b).squareRoot()
    }

    private func angle(_ a: Double, _ b: Double) -> Double {
        chroma(a, b) < 0.0005 ? 0 : (atan2(b, a) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
    }

    private func byte(_ channel: Double) -> Int {
        Int((channel * 255).rounded())
    }

    private func percent(_ value: Double) -> String {
        number(value * 100, 1) + "%"
    }

    private func number(_ value: Double, _ digits: Int) -> String {
        let scale = pow(10, Double(digits))
        let rounded = (value * scale).rounded() / scale + 0

        return rounded.formatted(
            .number.precision(.fractionLength(0...digits)).grouping(.never).locale(Locale(identifier: "en_US_POSIX"))
        )
    }
}
