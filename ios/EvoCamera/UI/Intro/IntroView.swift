import SwiftUI

/// 开场动画：左边丝带 + 右边 "Evo Camera"（Cormorant Garamond，Evo 正文色、Camera 陶土橙），
/// 一起缓缓浮现（1.7 秒），停一会儿后淡出进相机，整段约 3.1 秒。点一下可以跳过。
struct IntroView: View {
    var onFinish: () -> Void
    @EnvironmentObject private var settings: AppSettings
    @State private var ribbonIn = false
    @State private var wordIn = false
    @State private var finished = false

    /// 丝带图片的宽高比（Ribbon 图片 845×440）
    private static let ribbonAspect: CGFloat = 440.0 / 845.0
    private static let ease = Animation.timingCurve(0.2, 0.7, 0.2, 1, duration: 1.7)
    /// 从出现到开始淡出的时间（淡出本身 0.5 秒，在 RootView 里）
    static let holdDuration: TimeInterval = 2.6
    static let fadeDuration: TimeInterval = 0.5

    var body: some View {
        let p = settings.palette
        let ribbonW: CGFloat = 64
        GeometryReader { geo in
            HStack(spacing: 8) {
                Image("Ribbon")
                    .resizable()
                    .frame(width: ribbonW, height: ribbonW * Self.ribbonAspect)
                    .modifier(RiseIn(shown: ribbonIn))
                (Text("Evo").foregroundColor(p.fg) + Text(" Camera").foregroundColor(p.accent))
                    .font(.custom("CormorantGaramond-SemiBold", fixedSize: 33))
                    .lineLimit(1)
                    .fixedSize()
                    .modifier(RiseIn(shown: wordIn))
            }
            // 放在屏幕偏上（约 42% 高度处），和预览一致
            .position(x: geo.size.width / 2, y: geo.size.height * 0.42)
        }
        .background(p.bg.ignoresSafeArea())
        .contentShape(Rectangle())
        .onTapGesture { finish() }
        .onAppear {
            withAnimation(Self.ease.delay(0.25)) { ribbonIn = true }
            withAnimation(Self.ease.delay(0.4)) { wordIn = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.holdDuration) { finish() }
        }
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        onFinish()
    }
}

/// 从下方 8pt、略小、透明 → 原位，和预览里的 @keyframes up 一样
private struct RiseIn: ViewModifier {
    var shown: Bool
    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .scaleEffect(shown ? 1 : 0.96)
            .offset(y: shown ? 0 : 8)
    }
}
