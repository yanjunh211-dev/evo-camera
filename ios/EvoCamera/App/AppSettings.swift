import SwiftUI

enum AppTheme: String { case light, dark }
enum AppLanguage: String { case en, zh }

/// 用户偏好：主题、语言、构图相关开关。都存在 UserDefaults 里，下次打开还在。
final class AppSettings: ObservableObject {
    private let defaults = UserDefaults.standard

    @Published var theme: AppTheme { didSet { defaults.set(theme.rawValue, forKey: Keys.theme) } }
    @Published var language: AppLanguage { didSet { defaults.set(language.rawValue, forKey: Keys.language) } }
    /// 三分线网格
    @Published var showGrid: Bool { didSet { defaults.set(showGrid, forKey: Keys.grid) } }
    /// 水平仪
    @Published var showLevel: Bool { didSet { defaults.set(showLevel, forKey: Keys.level) } }
    /// AI 自动取景：构图完成后自动放大、移到推荐位置
    @Published var aiAutoZoom: Bool { didSet { defaults.set(aiAutoZoom, forKey: Keys.autoZoom) } }
    /// 48MP 最高像素：后置改用单个物理镜头（换镜头会停一下）。默认关：用多摄虚拟镜头，换镜头、变焦完全不停
    @Published var maxResolution: Bool { didSet { defaults.set(maxResolution, forKey: Keys.maxRes) } }

    private enum Keys {
        static let theme = "evo.theme", language = "evo.lang", grid = "evo.grid", level = "evo.level", autoZoom = "evo.autoZoom"
        static let maxRes = "evo.maxRes"
    }

    init() {
        // 默认浅色 + 英文（用户 2026-11-30 的决定），都可以在设置里切换
        theme = AppTheme(rawValue: defaults.string(forKey: Keys.theme) ?? "") ?? .light
        language = AppLanguage(rawValue: defaults.string(forKey: Keys.language) ?? "") ?? .en
        showGrid = defaults.object(forKey: Keys.grid) as? Bool ?? true
        showLevel = defaults.object(forKey: Keys.level) as? Bool ?? true
        aiAutoZoom = defaults.object(forKey: Keys.autoZoom) as? Bool ?? true
        // 用户 2026-12-05 决定：默认顺滑（多摄虚拟镜头），48MP 在设置里自己开
        maxResolution = defaults.object(forKey: Keys.maxRes) as? Bool ?? false
    }

    var tr: Tr { Tr(language) }
    var palette: Palette { theme == .dark ? .dark : .light }
}
