import SwiftUI

/// 开场动画（用户 2026-12-03 选的 J）：小丝带 + 完整的 "Evo Camera" 字样一起轻轻浮现，停一下，整页淡出进相机。
/// 约 1.8 秒，点一下可跳过。
struct IntroView: View {
    var onFinish: () -> Void
    @EnvironmentObject private var settings: AppSettings
    @State private var shown = false
    @State private var finished = false

    var body: some View {
        let p = settings.palette
        let ribbonW: CGFloat = 54
        let ribbonH = ribbonW * RibbonStroke.canvasSize.height / RibbonStroke.canvasSize.width
        ZStack {
            p.bg.ignoresSafeArea()
            HStack(spacing: 10) {
                Image("Ribbon").resizable().frame(width: ribbonW, height: ribbonH)
                    .scaleEffect(shown ? 1 : 0.86)
                Text("Evo Camera")
                    .font(.system(size: 24, weight: .semibold))
                    .tracking(0.3)
                    .foregroundStyle(p.fg)
                    .offset(x: shown ? 0 : -6)
            }
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 6)
        }
        .contentShape(Rectangle())
        .onTapGesture { finish() }
        .onAppear {
            withAnimation(.timingCurve(0.2, 0.7, 0.2, 1, duration: 0.7).delay(0.15)) { shown = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.7) { finish() }
        }
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        onFinish()
    }
}
