import SwiftUI

/// Colours and type from the Bir Varmışım design (the "Mairy" Design canvas).
enum Theme {
    static let paper = Color(hex: 0xF7F2E8)
    static let page = Color(hex: 0xFFFDF7)
    static let ink = Color(hex: 0x343B32)
    static let muted = Color(hex: 0x746B5E)
    static let line = Color(hex: 0xDED7C9)
    static let leaf = Color(hex: 0x526B52)
    static let leafDeep = Color(hex: 0x3E523E)
    static let sage = Color(hex: 0xA9B79B)
    static let ochre = Color(hex: 0xC69A54)
    static let clay = Color(hex: 0xB76149)
    static let clayDeep = Color(hex: 0x8F4A37)
    static let sidebar = Color(hex: 0xF1EBDF)
    static let sidebarSelected = Color(hex: 0xE4DCCB)
    static let tagFill = Color(hex: 0xF3E6D0)
    static let tagInk = Color(hex: 0x6E4F1C)
    static let danger = Color(hex: 0x9A4E39)

    /// Fraunces: titles, dates and her words.
    static func serif(_ size: CGFloat, italic: Bool = false, weight: Font.Weight = .regular) -> Font {
        let f = Font.custom("Fraunces", size: size).weight(weight)
        return italic ? f.italic() : f
    }

    /// Nunito Sans: controls and labels.
    static func sans(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        Font.custom("Nunito Sans", size: size).weight(weight)
    }

    /// Turkish capitals for the child's labels: "bitti" → "BİTTİ".
    static func label(_ text: String) -> String { text.uppercased(with: DayKey.turkish) }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}
