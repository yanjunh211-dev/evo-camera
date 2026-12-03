import SwiftUI

/// 配色：暖白 + 陶土橙，和网页版完全一致（浅色 / 深色两套）。
struct Palette {
    let bg: Color
    let surface: Color
    let chip: Color
    let fg: Color
    let muted: Color
    let line: Color
    let stage: Color
    let accent: Color
    let onAccent: Color
    let ok: Color

    static let light = Palette(
        bg: Color(hex: 0xFAF9F5), surface: Color(hex: 0xFFFFFF), chip: Color(hex: 0xEFEDE6),
        fg: Color(hex: 0x1F1E1B), muted: Color(hex: 0x77736A), line: Color(hex: 0xE3E0D6),
        stage: Color(hex: 0xF1EFE8), accent: Color(hex: 0xC96442), onAccent: .white, ok: Color(hex: 0x3F9D63))

    static let dark = Palette(
        bg: Color(hex: 0x262624), surface: Color(hex: 0x30302E), chip: Color(hex: 0x3A3936),
        fg: Color(hex: 0xF3F1EA), muted: Color(hex: 0xA8A49A), line: Color(hex: 0x44433F),
        stage: Color(hex: 0x1D1D1B), accent: Color(hex: 0xD97757), onAccent: Color(hex: 0x1F130D), ok: Color(hex: 0x62C486))
}

/// 画在取景画面上的 AI 动效颜色（两种主题下都一样，叠在照片上都清楚）
enum AIColors {
    static let glow = Color(hex: 0xE8875E)
    static let frame = Color(hex: 0xF3A888)
    static let dots = Color(hex: 0xFDE6D8)
    static let ok = Color(hex: 0x4FD17F)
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

extension Font {
    /// 小号说明文字
    static let evoCaption = Font.system(size: 11, weight: .medium)
    static let evoLabel = Font.system(size: 12, weight: .medium)
}
