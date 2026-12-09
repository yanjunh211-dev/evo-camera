import SwiftUI

/// 底部：相册缩略图、设置、快门、翻转镜头、滤镜
struct ControlsBar: View {
    @ObservedObject var store: CameraStore
    @ObservedObject private var motion: MotionManager
    var onSettings: () -> Void
    @EnvironmentObject private var settings: AppSettings

    init(store: CameraStore, onSettings: @escaping () -> Void) {
        self.store = store
        self.onSettings = onSettings
        motion = store.motion
    }

    var body: some View {
        let p = settings.palette, tr = settings.tr
        HStack(spacing: 0) {
            HStack(spacing: 14) {
                Button { if !store.gallery.isEmpty { store.reviewIndex = store.gallery.count - 1 } } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12).fill(p.chip)
                        if let img = store.gallery.last?.image {
                            Image(uiImage: img).resizable().scaledToFill()
                                .frame(width: 46, height: 46)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                .transition(.scale.combined(with: .opacity))
                                .id(store.gallery.last?.id)
                        }
                        RoundedRectangle(cornerRadius: 12).stroke(p.line, lineWidth: 1)
                    }
                    .frame(width: 46, height: 46)
                    .rotatesWithDevice(motion)
                }
                .accessibilityLabel(tr("lastPhoto"))
                .animation(.spring(response: 0.35, dampingFraction: 0.7), value: store.gallery.count)

                Button(action: onSettings) {
                    EvoIcon(name: "icon-adjust", size: 26).frame(width: 44, height: 44).rotatesWithDevice(motion)
                }
                .accessibilityLabel(tr("adjust"))
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            ShutterButton(store: store)

            HStack(spacing: 12) {
                Button { store.flip() } label: {
                    EvoIcon(name: "icon-flip", size: 26).frame(width: 44, height: 44).rotatesWithDevice(motion)
                }
                .accessibilityLabel(tr("flip"))
                Button { Haptics.tap(); store.togglePanel(.filter) } label: {
                    ZStack(alignment: .topTrailing) {
                        EvoIcon(name: "icon-filter", size: 26)
                            .foregroundStyle(store.openPanel == .filter ? p.accent : p.fg)
                        if store.filterActive {
                            Circle().fill(p.accent).frame(width: 7, height: 7).offset(x: 2, y: -1)
                        }
                    }
                    .frame(width: 44, height: 44)
                    .rotatesWithDevice(motion)
                }
                .accessibilityLabel(tr("filtersLabel"))
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 22)
    }
}

/// 快门：外圈 + 陶土橙实心圆；录像时红色，录制中变成红色圆角方块
struct ShutterButton: View {
    @ObservedObject var store: CameraStore
    @EnvironmentObject private var settings: AppSettings
    @State private var pressed = false

    var body: some View {
        let p = settings.palette
        let video = store.captureMode == .video
        let rec = store.isRecording
        let red = Color(hex: 0xD6453D)
        Button { store.shutter() } label: {
            ZStack {
                Circle().stroke(p.fg, lineWidth: 4).frame(width: 76, height: 76)
                RoundedRectangle(cornerRadius: rec ? 8 : 30)
                    .fill(video ? red : p.accent)
                    .frame(width: rec ? 30 : 60, height: rec ? 30 : 60)
                    .scaleEffect(pressed ? 0.9 : 1)
                if store.isCapturing {
                    ProgressView().tint(p.onAccent)
                }
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.75), value: rec)
            .animation(.easeOut(duration: 0.1), value: pressed)
        }
        .buttonStyle(PressStyle(pressed: $pressed))
        .accessibilityLabel(settings.tr("shoot"))
    }
}

private struct PressStyle: ButtonStyle {
    @Binding var pressed: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .onChange(of: configuration.isPressed) { _, v in pressed = v }
    }
}
