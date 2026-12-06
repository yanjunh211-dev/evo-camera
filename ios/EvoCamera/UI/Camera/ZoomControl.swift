import SwiftUI

/// 变焦：平时是镜头按钮（.5 / 1 / 2 / 4…），在按钮上左右拖就展开成半圆转盘，跟着手指连续变焦；
/// 松手一会儿后收回成按钮。
struct ZoomControl: View {
    @ObservedObject var camera: CameraService
    @ObservedObject var motion: MotionManager
    let accent: Color

    @State private var dialShown = false
    /// 正在拖：开始拖时的倍数 / 现在要的倍数（显示用这个，不等相机回报，跟手）
    @State private var dragStart: CGFloat?
    @State private var dragZoom: CGFloat?
    @State private var lastStop: Int?
    @State private var hideTask: Task<Void, Never>?

    var body: some View {
        let stops = camera.lensStops
        ZStack(alignment: .bottom) {
            if dialShown {
                ZoomDial(zoom: dragZoom ?? camera.zoom, minZoom: stops.first ?? 1, maxZoom: camera.maxZoom,
                         stops: stops, accent: accent)
                    .transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .bottom)))
            } else {
                LensButtons(camera: camera, motion: motion)
                    .transition(.opacity)
            }
        }
        .contentShape(Rectangle())
        .highPriorityGesture(drag(stops: stops))
        .opacity(stops.count > 1 ? 1 : 0)
        .allowsHitTesting(stops.count > 1)
    }

    private func drag(stops: [CGFloat]) -> some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { v in
                if dragStart == nil {
                    dragStart = camera.zoom
                    lastStop = Self.stopIndex(camera.zoom, stops)
                    camera.setPinching(true)
                    hideTask?.cancel()
                    withAnimation(.easeOut(duration: 0.18)) { dialShown = true }
                }
                // 手指往左，转盘往左转，倍数变大；转盘上的刻度跟着手指走
                var z = (dragStart ?? 1) * CGFloat(pow(2, -Double(v.translation.width / ZoomDial.pointsPerDoubling)))
                z = clamp(z, stops.first ?? 1, max(camera.maxZoom, stops.last ?? 1))
                // 经过镜头档位（.5 / 1 / 2 / 4）时稍微吸一下，并轻震一下
                if let s = stops.first(where: { abs(log2(Double(z / $0))) < 0.035 }) { z = s }
                let idx = Self.stopIndex(z, stops)
                if idx != lastStop { lastStop = idx; Haptics.tap() }
                dragZoom = z
                camera.setZoom(z)
            }
            .onEnded { _ in
                dragStart = nil
                camera.setPinching(false)
                hideTask = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 1_400_000_000)
                    guard !Task.isCancelled else { return }
                    dragZoom = nil
                    withAnimation(.easeOut(duration: 0.22)) { dialShown = false }
                }
            }
    }

    private static func stopIndex(_ z: CGFloat, _ stops: [CGFloat]) -> Int? {
        stops.lastIndex { z >= $0 - 0.001 }
    }
}

/// 半圆变焦转盘：一大圆的上沿，刻度按倍数的对数排（每翻一倍转同样的角度），
/// 当前倍数永远在正上方的指针处，镜头档位是长刻度 + 数字。
struct ZoomDial: View {
    let zoom: CGFloat
    let minZoom: CGFloat
    let maxZoom: CGFloat
    let stops: [CGFloat]
    let accent: Color

    static let radius: CGFloat = 330
    static let degreesPerDoubling: Double = 21
    /// 手指拖多少点 = 倍数翻一倍（和刻度在圆弧上走的距离一样，所以刻度跟着手指走）
    static var pointsPerDoubling: CGFloat { radius * CGFloat(degreesPerDoubling * .pi / 180) }
    static let height: CGFloat = 112
    /// 圆弧最高点离顶部的距离（上面放当前倍数）
    private static let top: CGFloat = 40

    var body: some View {
        Canvas { ctx, size in
            let r = Self.radius
            let center = CGPoint(x: size.width / 2, y: Self.top + r)
            func point(_ deg: Double, _ radius: CGFloat) -> CGPoint {
                let a = (deg - 90) * .pi / 180
                return CGPoint(x: center.x + radius * CGFloat(cos(a)), y: center.y + radius * CGFloat(sin(a)))
            }
            // 底色：一条粗圆弧
            var band = Path()
            band.move(to: point(-50, r - 24))
            for deg in stride(from: -48.0, through: 50, by: 2) { band.addLine(to: point(deg, r - 24)) }
            ctx.stroke(band, with: .color(.black.opacity(0.38)), lineWidth: 56)

            // 刻度：每翻一倍 10 格
            let lzMin = log2(Double(minZoom)), lzMax = log2(Double(max(maxZoom, minZoom))), lzNow = log2(Double(zoom))
            let stopLogs = stops.map { log2(Double($0)) }
            for k in Int((lzMin * 10).rounded(.down))...Int((lzMax * 10).rounded(.up)) {
                let lz = Double(k) / 10
                guard lz >= lzMin - 1e-6, lz <= lzMax + 1e-6 else { continue }
                let deg = (lz - lzNow) * Self.degreesPerDoubling
                guard abs(deg) < 46 else { continue }
                let major = stopLogs.contains { abs($0 - lz) < 0.05 }
                var tick = Path()
                tick.move(to: point(deg, r - 2))
                tick.addLine(to: point(deg, r - (major ? 15 : 8)))
                ctx.stroke(tick, with: .color(.white.opacity(major ? 0.95 : 0.5)), lineWidth: major ? 1.6 : 1)
            }
            // 档位数字
            for (s, lz) in zip(stops, stopLogs) {
                let deg = (lz - lzNow) * Self.degreesPerDoubling
                guard abs(deg) < 44 else { continue }
                let label = Text(LensButtons.fmt(s)).font(.system(size: 12, weight: .semibold)).foregroundColor(.white)
                ctx.draw(label, at: point(deg, r - 30))
            }
            // 指针：正上方一小段
            var needle = Path()
            needle.move(to: point(0, r + 4))
            needle.addLine(to: point(0, r - 17))
            ctx.stroke(needle, with: .color(accent), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
            // 当前倍数
            let value = Text(LensButtons.fmt(zoom) + "×").font(.system(size: 15, weight: .bold).monospacedDigit()).foregroundColor(accent)
            ctx.draw(value, at: CGPoint(x: center.x, y: Self.top - 18))
        }
        .frame(maxWidth: .infinity)
        .frame(height: Self.height)
        .shadow(color: .black.opacity(0.25), radius: 2)
    }
}

/// 镜头按钮：0.5 / 1 / 2 / 4，当前镜头显示实际倍数
struct LensButtons: View {
    @ObservedObject var camera: CameraService
    @ObservedObject var motion: MotionManager

    var body: some View {
        let stops = camera.lensStops
        let active = stops.last(where: { camera.zoom >= $0 - 0.05 }) ?? stops.first ?? 1
        HStack(spacing: 6) {
            ForEach(stops, id: \.self) { s in
                let on = s == active
                Button { Haptics.tap(); camera.setZoom(s, ramp: true) } label: {
                    Text(on ? Self.fmt(camera.zoom) + "×" : Self.fmt(s))
                        .font(.system(size: on ? 12 : 11, weight: .bold))
                        .foregroundStyle(on ? Color(hex: 0x1F1E1B) : .white)
                        .frame(minWidth: on ? 40 : 34, minHeight: 34)
                        .padding(.horizontal, on ? 4 : 0)
                        .background(on ? Color.white.opacity(0.9) : Color.black.opacity(0.25), in: Capsule())
                        .rotatesWithDevice(motion)
                }
            }
        }
        .padding(4)
        .background(Color(hex: 0x141412, opacity: 0.45), in: Capsule())
    }

    static func fmt(_ z: CGFloat) -> String {
        let v = (z * 10).rounded() / 10
        if v < 1 { return String(format: ".%d", Int((v * 10).rounded())) }
        return v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v)
    }
}
