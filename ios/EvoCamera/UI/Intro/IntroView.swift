import SwiftUI

/// 开场动画：陶土橙莫比乌斯丝带沿中心线"一笔画出"，画完淡出进相机（约 2 秒，点一下可跳过）。
/// 和网页版一样：用一支很粗、边缘柔和的笔沿丝带中心线描过去，笔画到哪里丝带就显出到哪里。
struct IntroView: View {
    var onFinish: () -> Void
    @EnvironmentObject private var settings: AppSettings
    @State private var start = Date()
    @State private var finished = false

    private let drawDelay = 0.15, drawDuration = 1.3

    var body: some View {
        let p = settings.palette
        GeometryReader { geo in
            let w = min(geo.size.width * 0.34, 150)
            let h = w * RibbonStroke.canvasSize.height / RibbonStroke.canvasSize.width
            TimelineView(.animation) { tl in
                let t = tl.date.timeIntervalSince(start)
                let prog = CGFloat(Self.ease(clamp((t - drawDelay) / drawDuration, 0, 1)))
                let fullOpacity = clamp((t - 1.4) / 0.35, 0, 1)
                let footOpacity = clamp((t - 0.5) / 0.6, 0, 1)
                ZStack {
                    p.bg.ignoresSafeArea()
                    ZStack {
                        Image("Ribbon").resizable().frame(width: w, height: h)
                            .mask(
                                Canvas { ctx, size in
                                    let rect = CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h)
                                    let path = RibbonStroke.path(in: rect).trimmedPath(from: 0, to: prog)
                                    let lw = RibbonStroke.penWidth * w / RibbonStroke.canvasSize.width
                                    ctx.addFilter(.blur(radius: lw * 0.09))
                                    ctx.stroke(path, with: .color(.white), style: StrokeStyle(lineWidth: lw, lineCap: .round, lineJoin: .round))
                                }
                                .frame(width: w * 1.3, height: h * 1.6)
                            )
                        Image("Ribbon").resizable().frame(width: w, height: h).opacity(fullOpacity)
                    }
                    .offset(y: -geo.size.height * 0.06)

                    VStack {
                        Spacer()
                        Text("EVO CAMERA")
                            .font(.system(size: 10, weight: .medium))
                            .tracking(0.8)
                            .foregroundStyle(p.muted)
                            .opacity(footOpacity)
                            .padding(.bottom, 22)
                    }
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { finish() }
        }
        .onAppear {
            start = Date()
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { finish() }
        }
    }

    /// 和网页版一样的缓动曲线 cubic-bezier(.35,.15,.45,.95)
    static func ease(_ x: Double) -> Double {
        let x1 = 0.35, y1 = 0.15, x2 = 0.45, y2 = 0.95
        func bx(_ t: Double) -> Double { 3 * (1 - t) * (1 - t) * t * x1 + 3 * (1 - t) * t * t * x2 + t * t * t }
        func by(_ t: Double) -> Double { 3 * (1 - t) * (1 - t) * t * y1 + 3 * (1 - t) * t * t * y2 + t * t * t }
        var lo = 0.0, hi = 1.0
        for _ in 0..<20 { let m = (lo + hi) / 2; if bx(m) < x { lo = m } else { hi = m } }
        return by((lo + hi) / 2)
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        onFinish()
    }
}
