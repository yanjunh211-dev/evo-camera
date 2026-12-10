import SwiftUI

/// 滤镜面板：放在取景下面（换掉工具栏），像 iPhone"摄影风格"那样的调色盘 + 强度滑杆（用户 2026-12-09）
struct FilterPanel: View {
    @ObservedObject var store: CameraStore
    @EnvironmentObject private var settings: AppSettings
    /// 面板总高度（CameraScreen 按它缩小取景）
    static let height: CGFloat = 184

    var body: some View {
        let p = settings.palette, tr = settings.tr
        VStack(spacing: 10) {
            HStack(alignment: .center, spacing: 16) {
                StylePad(tone: Binding(get: { store.params.tone }, set: { store.params.tone = $0 }),
                         color: Binding(get: { store.params.color }, set: { store.params.color = $0 }),
                         labels: (tr("stLight"), tr("stDark"), tr("stMuted"), tr("stRich")),
                         onEnd: { store.rememberStyle() })
                    .frame(width: 124, height: 124)
                VStack(alignment: .leading, spacing: 12) {
                    FilterStrip(store: store, size: 44)
                    HStack(spacing: 16) {
                        value(tr("stTone"), Self.signed100(store.params.tone))
                        value(tr("stColor"), Self.signed100(store.params.color))
                        value(tr("stIntensity"), "\(Int((store.params.strength * 100).rounded()))")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 12) {
                Text(tr("stIntensity")).font(.evoLabel).foregroundStyle(p.muted)
                Slider(value: Binding(get: { store.params.strength }, set: { store.params.strength = $0 }), in: 0...1,
                       onEditingChanged: { editing in if !editing { store.rememberStyle() } })
                Button {
                    Haptics.tap()
                    store.selectPreset(store.presetIndex, restoreStyle: false)
                } label: {
                    Image(systemName: "arrow.counterclockwise").font(.system(size: 13, weight: .medium))
                }
                .foregroundStyle(p.muted)
                .accessibilityLabel(tr("edReset"))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .tint(p.accent)
    }

    private func value(_ label: String, _ v: String) -> some View {
        let p = settings.palette
        return VStack(alignment: .leading, spacing: 1) {
            Text(label).font(.evoCaption).foregroundStyle(p.muted)
            Text(v).font(.system(size: 15, weight: .semibold).monospacedDigit()).foregroundStyle(p.fg)
        }
    }

    static func signed100(_ v: Double) -> String {
        let n = Int((v * 100).rounded())
        return n == 0 ? "0" : (n > 0 ? "+\(n)" : "−\(-n)")
    }
}

/// 调色盘方块：上下 = 影调（亮 / 暗），左右 = 颜色（淡 / 浓）。拖动实时生效，双击回中间，经过中间轻震一下
struct StylePad: View {
    @Binding var tone: Double
    @Binding var color: Double
    /// 上、下、左、右四个角标
    let labels: (String, String, String, String)
    var onEnd: () -> Void
    @EnvironmentObject private var settings: AppSettings
    @State private var atCenter = true

    var body: some View {
        let p = settings.palette
        GeometryReader { geo in
            let s = geo.size.width
            ZStack {
                LinearGradient(colors: [Color(hex: 0x8F8C87), Color(hex: 0xB59A86), p.accent], startPoint: .leading, endPoint: .trailing)
                LinearGradient(colors: [.white.opacity(0.45), .clear, .black.opacity(0.7)], startPoint: .top, endPoint: .bottom)
                Canvas { ctx, size in
                    for i in 1..<8 {
                        for j in 1..<8 {
                            let r = CGRect(x: size.width * CGFloat(i) / 8 - 1.2, y: size.height * CGFloat(j) / 8 - 1.2, width: 2.4, height: 2.4)
                            ctx.fill(Path(ellipseIn: r), with: .color(.white.opacity(0.75)))
                        }
                    }
                }
                Text(labels.0).position(x: s / 2, y: 10)
                Text(labels.1).position(x: s / 2, y: s - 10)
                Text(labels.2).position(x: 10, y: s / 2)
                Text(labels.3).position(x: s - 10, y: s / 2)
                ZStack {
                    Circle().stroke(.white, lineWidth: 3).frame(width: 26, height: 26)
                    Circle().fill(p.accent).frame(width: 11, height: 11)
                }
                .shadow(color: .black.opacity(0.25), radius: 3, y: 1)
                .position(x: CGFloat((color + 1) / 2) * s, y: CGFloat((1 - tone) / 2) * s)
            }
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(.white.opacity(0.85))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(p.line, lineWidth: 1))
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { v in
                    var c = Self.clamp(Double(v.location.x / s) * 2 - 1)
                    var t = Self.clamp(1 - Double(v.location.y / s) * 2)
                    // 靠近中线就吸住，方便回到原样
                    if abs(c) < 0.05 { c = 0 }
                    if abs(t) < 0.05 { t = 0 }
                    let center = c == 0 && t == 0
                    if center && !atCenter { Haptics.tap() }
                    atCenter = center
                    color = c; tone = t
                }
                .onEnded { _ in onEnd() })
            .simultaneousGesture(TapGesture(count: 2).onEnded {
                Haptics.tap()
                tone = 0; color = 0; atCenter = true
                onEnd()
            })
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel("\(labels.0)/\(labels.1) \(FilterPanel.signed100(tone)), \(labels.2)/\(labels.3) \(FilterPanel.signed100(color))")
    }

    private static func clamp(_ v: Double) -> Double { min(1, max(-1, v)) }
}
