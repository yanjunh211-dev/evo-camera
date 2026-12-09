import SwiftUI

/// 细线图标（来自网页版的那套 1.5 线宽图标，SVG 放在 Assets 里，按文字颜色着色）
struct EvoIcon: View {
    let name: String
    var size: CGFloat = 24

    var body: some View {
        Image(name)
            .renderingMode(.template)
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: size, height: size)
    }
}

/// 横拿手机时图标跟着转
struct RotatesWithDevice: ViewModifier {
    @ObservedObject var motion: MotionManager
    func body(content: Content) -> some View {
        content.rotationEffect(.degrees(motion.uiRotation))
    }
}

extension View {
    func rotatesWithDevice(_ motion: MotionManager) -> some View { modifier(RotatesWithDevice(motion: motion)) }
}
