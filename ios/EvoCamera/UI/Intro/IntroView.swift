import SwiftUI
import UIKit

/// 开场动画（方案 B · 光点汇聚）：陶土橙光点从四周飞来，拼成丝带，然后丝带显出、整页淡出进相机。
/// 和 AI 构图的扫描光点是同一种语言。约 2 秒，点一下可跳过。
struct IntroView: View {
    var onFinish: () -> Void
    @EnvironmentObject private var settings: AppSettings
    @State private var start = Date()
    @State private var finished = false
    @State private var dots: [Dot] = []

    struct Dot {
        var target: CGPoint   // 丝带上的位置（0–1）
        var from: CGPoint     // 起点（相对丝带框，可以在框外很远）
        var delay: Double
    }

    var body: some View {
        let p = settings.palette
        GeometryReader { geo in
            let w = min(geo.size.width * 0.36, 160)
            let h = w * RibbonStroke.canvasSize.height / RibbonStroke.canvasSize.width
            TimelineView(.animation) { tl in
                let t = tl.date.timeIntervalSince(start)
                let reveal = clamp((t - 1.15) / 0.35, 0, 1)
                ZStack {
                    p.bg.ignoresSafeArea()
                    Canvas { ctx, size in
                        let ox = (size.width - w) / 2, oy = (size.height - h) / 2
                        let dotColor = Color(hex: 0xD97757)
                        for d in dots {
                            let u = Self.easeOut(clamp((t - 0.15 - d.delay) / 0.9, 0, 1))
                            let x = d.from.x + (d.target.x - d.from.x) * u
                            let y = d.from.y + (d.target.y - d.from.y) * u
                            let a = (1 - reveal) * (0.35 + 0.65 * u)
                            let r: CGFloat = 1.7
                            ctx.fill(Path(ellipseIn: CGRect(x: ox + x * w - r, y: oy + y * h - r, width: r * 2, height: r * 2)),
                                     with: .color(dotColor.opacity(a)))
                        }
                    }
                    .allowsHitTesting(false)
                    Image("Ribbon").resizable().frame(width: w, height: h).opacity(reveal)
                }
                .offset(y: 0)
            }
            .contentShape(Rectangle())
            .onTapGesture { finish() }
        }
        .onAppear {
            dots = Self.makeDots()
            start = Date()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.9) { finish() }
        }
    }

    static func easeOut(_ x: Double) -> Double { 1 - pow(1 - x, 3) }

    /// 从丝带图片的不透明像素里取点，每个点给一个四周的随机起点
    static func makeDots() -> [Dot] {
        guard let cg = UIImage(named: "Ribbon")?.cgImage else { return [] }
        let W = 114, H = 60
        var px = [UInt8](repeating: 0, count: W * H * 4)
        let ok: Bool = px.withUnsafeMutableBytes { raw in
            guard let ctx = CGContext(data: raw.baseAddress, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: W, height: H))
            return true
        }
        guard ok else { return [] }
        var out: [Dot] = []
        for y in stride(from: 0, to: H, by: 2) {
            for x in stride(from: 0, to: W, by: 2) where px[(y * W + x) * 4 + 3] > 140 {
                let target = CGPoint(x: (CGFloat(x) + 0.5) / CGFloat(W), y: (CGFloat(y) + 0.5) / CGFloat(H))
                let from = CGPoint(x: 0.5 + CGFloat.random(in: -1.1...1.1), y: 0.5 + CGFloat.random(in: -2.5...2.5))
                out.append(Dot(target: target, from: from, delay: Double.random(in: 0...0.35)))
            }
        }
        return out
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        onFinish()
    }
}
