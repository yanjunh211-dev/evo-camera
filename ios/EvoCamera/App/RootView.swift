import SwiftUI

/// 开场动画（丝带 + Evo Camera 字样浮现）结束后淡出进相机。相机在动画期间就已经在后台打开了。
struct RootView: View {
    @EnvironmentObject private var settings: AppSettings
    @StateObject private var store = CameraStore()
    @State private var showIntro = true

    var body: some View {
        ZStack {
            CameraScreen(store: store)
            if showIntro {
                IntroView {
                    withAnimation(.easeOut(duration: IntroView.fadeDuration)) { showIntro = false }
                }
                .transition(.opacity)
                .zIndex(1)
            }
        }
        .onAppear { store.attach(settings: settings) }
    }
}
