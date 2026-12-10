import SwiftUI

/// 取景下方的工具：构图 / 曝光 / 白平衡 / 画幅 / 定时 / 导入
struct ToolBar: View {
    @ObservedObject var store: CameraStore
    @ObservedObject private var camera: CameraService
    @ObservedObject private var motion: MotionManager
    var onImport: () -> Void
    @EnvironmentObject private var settings: AppSettings

    init(store: CameraStore, onImport: @escaping () -> Void) {
        self.store = store
        self.onImport = onImport
        camera = store.camera
        motion = store.motion
    }

    var body: some View {
        let tr = settings.tr
        let photo = store.captureMode == .photo
        HStack(spacing: 0) {
            if store.aiAvailable {
                tool("icon-framing", tr("tlMode"), value: store.aiOn ? tr("on") : nil, active: store.aiOn) { store.toggleAI() }
            }
            tool("icon-ev", tr("tlEv"), value: Self.signed(store.ev), active: store.openPanel == .ev) { store.togglePanel(.ev) }
            tool("icon-wb", tr("tlWb"), value: store.whiteBalance.map { "\(Int($0))K" },
                 active: store.openPanel == .wb || store.whiteBalance != nil) { store.togglePanel(.wb) }
            if photo {
                tool("icon-ratio", tr("tlRatio"), value: store.ratio.rawValue, active: false) { store.cycleRatio() }
                tool("icon-timer", tr("tlTimer"), value: store.timer > 0 ? "\(store.timer)s" : nil, active: store.timer > 0) { store.cycleTimer() }
            }
            tool("icon-import", tr("tlImport"), value: nil, active: false, action: onImport)
        }
        .padding(.horizontal, 8)
    }

    static func signed(_ v: Double) -> String? {
        abs(v) < 0.05 ? nil : (v > 0 ? "+" : "−") + String(format: "%.1f", abs(v))
    }

    private func tool(_ icon: String, _ label: String, value: String?, active: Bool, action: @escaping () -> Void) -> some View {
        let p = settings.palette
        return Button {
            Haptics.tap(); action()
        } label: {
            VStack(spacing: 5) {
                EvoIcon(name: icon)
                    .foregroundStyle(active ? p.accent : p.fg)
                    .rotatesWithDevice(motion)
                HStack(spacing: 3) {
                    Text(label)
                    if let value {
                        Text(value)
                            .font(.system(size: 9, weight: .semibold).monospacedDigit())
                            .padding(.horizontal, 4).padding(.vertical, 1)
                            .background(p.accent.opacity(0.14), in: Capsule())
                            .foregroundStyle(p.accent)
                    }
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(p.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// 浮在取景下沿的调节条：曝光滑块、白平衡（自动 / 手动色温），滤镜条
struct ToolPanelView: View {
    @ObservedObject var store: CameraStore
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        let p = settings.palette
        Group {
            switch store.openPanel {
            case .none, .videoFormat, .filter:
                // 滤镜面板不浮在取景上，见 CameraScreen
                EmptyView()
            case .ev:
                panel { slider(value: $store.ev, range: -2...2, step: 0.1, label: settings.tr("tlEv")) }
            case .wb:
                panel { whiteBalanceRow }
            }
        }
        .animation(.spring(response: 0.32, dampingFraction: 0.88), value: store.openPanel)
        .tint(p.accent)
    }

    private func panel<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        content()
            .padding(.horizontal, 16).padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            .background(settings.palette.surface.opacity(0.94), in: UnevenRoundedRectangle(topLeadingRadius: 14, topTrailingRadius: 14))
            .shadow(color: .black.opacity(0.08), radius: 6, y: -2)
            .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    /// 白平衡：自动按钮 + 色温滑杆（往左偏冷、往右偏暖，一拖就变成手动）
    private var whiteBalanceRow: some View {
        let p = settings.palette
        let auto = store.whiteBalance == nil
        let kelvin = store.whiteBalance ?? store.autoKelvin
        return HStack(spacing: 10) {
            Button { store.whiteBalance = nil } label: {
                Text(settings.tr("wbAuto"))
                    .font(.system(size: 12, weight: .semibold))
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .foregroundStyle(auto ? Color.white : p.accent)
                    .background(auto ? p.accent : p.accent.opacity(0.12), in: Capsule())
            }
            .buttonStyle(.plain)
            HStack(spacing: 6) {
                Circle().fill(Color(hex: 0x7FA6DD)).frame(width: 7, height: 7)
                Slider(value: Binding(get: { kelvin }, set: { store.whiteBalance = $0 }), in: CameraStore.kelvinRange, step: 100)
                Circle().fill(Color(hex: 0xEFAE55)).frame(width: 7, height: 7)
            }
            .frame(maxWidth: 320)
            Text("\(Int(kelvin))K")
                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                .foregroundStyle(auto ? p.muted : p.fg)
                .frame(width: 48)
        }
    }

    private func slider(value: Binding<Double>, range: ClosedRange<Double>, step: Double, label: String) -> some View {
        HStack(spacing: 12) {
            Text(label).font(.evoLabel).foregroundStyle(settings.palette.muted)
            Slider(value: value, in: range, step: step)
                .frame(maxWidth: 340)
            Text(ToolBar.signed(value.wrappedValue) ?? "0")
                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                .frame(width: 36)
            Button { value.wrappedValue = 0 } label: {
                Image(systemName: "arrow.counterclockwise").font(.system(size: 13, weight: .medium))
            }
            .foregroundStyle(settings.palette.muted)
        }
    }
}

/// 滤镜条：每个滤镜一个小圆样图（现在只有"原片"，以后一个一个加）
struct FilterStrip: View {
    @ObservedObject var store: CameraStore
    /// 样图边长
    var size: CGFloat = 52
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        let p = settings.palette
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 14) {
                ForEach(FilterPreset.all) { f in
                    Button { store.selectPreset(f.id) } label: {
                        VStack(spacing: 5) {
                            FilterSwatch(params: f.params)
                                .frame(width: size, height: size)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(store.presetIndex == f.id ? p.accent : p.line, lineWidth: store.presetIndex == f.id ? 2 : 1))
                            Text(settings.tr(f.nameKey)).font(.evoCaption)
                                .foregroundStyle(store.presetIndex == f.id ? p.fg : p.muted)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 4)
        }
    }
}

/// 滤镜样图：内置的一张小样图（天空 + 暖色墙 + 地面）真的套一遍滤镜算出来，按滤镜缓存，不读取景画面
struct FilterSwatch: View {
    let params: FilterParams
    var body: some View {
        if let img = SwatchRenderer.image(params) {
            Image(decorative: img, scale: 2).resizable()
        } else {
            Color.gray
        }
    }
}

enum SwatchRenderer {
    private static var cache: [Int: CGImage] = [:]
    private static let context = CIContext()
    private static let base: CIImage? = {
        let w = 104, h = 104
        guard let cg = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                 space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let stops: [(CGFloat, UInt32)] = [(0, 0x7FA9D6), (0.38, 0xBFD6E6), (0.42, 0xE9C892), (0.68, 0xB8784C), (0.72, 0x5E6B4B), (1, 0x2C2A26)]
        let colors = stops.map { s -> CGColor in
            let v = s.1
            return CGColor(srgbRed: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
        }
        guard let grad = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: colors as CFArray, locations: stops.map { $0.0 }) else { return nil }
        cg.drawLinearGradient(grad, start: CGPoint(x: 0, y: h), end: CGPoint(x: 0, y: 0), options: [])
        return cg.makeImage().map { CIImage(cgImage: $0) }
    }()

    /// 只按滤镜底色缓存（样图不跟调色盘变）
    static func image(_ p: FilterParams) -> CGImage? {
        if let c = cache[p.look] { return c }
        guard let base else { return nil }
        let out = FilterEngine.apply(base, FilterParams(look: p.look), grainScale: 1)
        let img = context.createCGImage(out, from: base.extent)
        cache[p.look] = img
        return img
    }
}
