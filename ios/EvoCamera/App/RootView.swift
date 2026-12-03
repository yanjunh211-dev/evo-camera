import SwiftUI

/// 开场动画（丝带一笔画出）结束后直接进相机。相机在动画期间就已经在后台打开了。
struct RootView: View {
    @EnvironmentObject private var settings: AppSettings
    @StateObject private var store = CameraStore()
    @State private var showIntro = true

    var body: some View {
        ZStack {
            CameraScreen(store: store)
            if showIntro {
                IntroView {
                    withAnimation(.easeOut(duration: 0.5)) { showIntro = false }
                }
                .transition(.opacity)
                .zIndex(1)
            }
        }
        .onAppear { store.attach(settings: settings) }
    }
}
