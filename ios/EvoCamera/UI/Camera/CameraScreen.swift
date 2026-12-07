import PhotosUI
import SwiftUI

/// 相机主界面：顶部（录像/拍照、闪光灯、自动拍、录像格式）→ 取景 → 工具栏 → 快门栏
struct CameraScreen: View {
    @ObservedObject var store: CameraStore
    @EnvironmentObject private var settings: AppSettings
    @State private var showSettings = false
    @State private var pickerItem: PhotosPickerItem?
    @State private var showPicker = false

    var body: some View {
        let p = settings.palette
        GeometryReader { geo in
            let topH: CGFloat = 52
            let bottomH: CGFloat = 196
            let maxVF = max(200, geo.size.height - topH - bottomH)
            let vfW = min(geo.size.width, maxVF * store.displayAspect)
            let vfH = vfW / store.displayAspect
            VStack(spacing: 0) {
                TopBar(store: store)
                    .frame(height: topH)
                Viewfinder(store: store)
                    .frame(width: vfW, height: vfH)
                    .frame(maxWidth: .infinity)
                    .overlay(alignment: .bottom) {
                        ToolPanelView(store: store)
                    }
                    .animation(.spring(response: 0.38, dampingFraction: 0.86), value: store.displayAspect)
                Spacer(minLength: 0)
                ToolBar(store: store, onImport: { showPicker = true })
                    .padding(.bottom, 10)
                ControlsBar(store: store, onSettings: { showSettings = true })
                    .padding(.bottom, 14)
            }
        }
        .background(p.bg.ignoresSafeArea())
        .foregroundStyle(p.fg)
        .sheet(isPresented: $showSettings) {
            SettingsSheet(store: store).environmentObject(settings)
        }
        .photosPicker(isPresented: $showPicker, selection: $pickerItem, matching: .images)
        .onChange(of: pickerItem) { _, item in
            if let item { store.importPhoto(item); pickerItem = nil }
        }
        .fullScreenCover(isPresented: Binding(get: { store.reviewIndex != nil }, set: { if !$0 { store.reviewIndex = nil } })) {
            ReviewView(store: store).environmentObject(settings)
        }
    }
}

// MARK: - 顶部

struct TopBar: View {
    @ObservedObject var store: CameraStore
    @ObservedObject private var camera: CameraService
    @ObservedObject private var motion: MotionManager
    @EnvironmentObject private var settings: AppSettings

    init(store: CameraStore) {
        self.store = store
        camera = store.camera
        motion = store.motion
    }

    var body: some View {
        let p = settings.palette, tr = settings.tr
        ZStack {
            CaptureModeSwitch(mode: $store.captureMode)
            HStack(spacing: 6) {
                Spacer()
                if store.captureMode == .video, let current = camera.videoFormat, camera.videoOptions.count > 1 {
                    VideoFormatMenu(current: current, options: camera.videoOptions) { settings.videoFormat = $0.id }
                        .disabled(store.isRecording)
                        .opacity(store.isRecording ? 0.5 : 1)
                        .rotatesWithDevice(motion)
                }
                if camera.hasFlash && store.captureMode == .photo {
                    Button { store.cycleFlash() } label: {
                        ZStack(alignment: .topTrailing) {
                            EvoIcon(name: store.flash == .off ? "icon-flash-off" : "icon-flash-on")
                                .foregroundStyle(store.flash == .on ? p.accent : p.fg)
                            if store.flash == .auto {
                                Text("A").font(.system(size: 9, weight: .bold)).foregroundStyle(p.accent).offset(x: 4, y: -2)
                            }
                        }
                        .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(tr("flash"))
                    .rotatesWithDevice(motion)
                }
                if store.aiAvailable && store.aiOn {
                    Button { store.autoShoot.toggle(); store.showToast(tr(store.autoShoot ? "autoOn" : "autoOff")) } label: {
                        EvoIcon(name: "icon-auto-shoot")
                            .foregroundStyle(store.autoShoot ? p.accent : p.fg)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(tr("autoShoot"))
                    .rotatesWithDevice(motion)
                }
            }
            .padding(.horizontal, 10)
        }
    }
}

/// 录像格式：右上角的小胶囊（比如"4K · 60"），点开列出这颗镜头能录的分辨率和帧率
struct VideoFormatMenu: View {
    let current: VideoFormat
    let options: [VideoFormat]
    let onSelect: (VideoFormat) -> Void
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        let p = settings.palette
        Menu {
            Section(settings.tr("videoFormat")) {
                ForEach(options) { f in
                    Button { Haptics.tap(); onSelect(f) } label: {
                        if f == current {
                            Label("\(f.resolution) · \(f.fps) fps", systemImage: "checkmark")
                        } else {
                            Text("\(f.resolution) · \(f.fps) fps")
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Text(current.resolution)
                Circle().fill(p.accent).frame(width: 3, height: 3)
                Text("\(current.fps)")
            }
            .font(.system(size: 13, weight: .semibold).monospacedDigit())
            .foregroundStyle(p.fg)
            .padding(.horizontal, 11)
            .frame(height: 28)
            .background(p.surface, in: Capsule())
            .overlay(Capsule().stroke(p.line, lineWidth: 1))
            .frame(height: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(settings.tr("videoFormat"))
    }
}

/// 录像 / 拍照：居中的文字切换，选中项在正中，下方一个小橙点
struct CaptureModeSwitch: View {
    @Binding var mode: CaptureMode
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        let p = settings.palette, tr = settings.tr
        HStack(spacing: 22) {
            ForEach([CaptureMode.video, .photo], id: \.self) { m in
                Button {
                    withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) { mode = m }
                } label: {
                    Text(tr(m == .video ? "video" : "photo"))
                        .font(.system(size: 16, weight: mode == m ? .semibold : .medium))
                        .foregroundStyle(mode == m ? p.fg : p.muted)
                        .scaleEffect(mode == m ? 1 : 0.94)
                }
            }
        }
        // 选中项移到正中
        .offset(x: mode == .photo ? -32 : 32)
        .frame(width: 190, height: 40)
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.28),
                                     .init(color: .black, location: 0.72), .init(color: .clear, location: 1)],
                             startPoint: .leading, endPoint: .trailing))
        .overlay(alignment: .bottom) {
            Circle().fill(p.accent).frame(width: 5, height: 5).offset(y: -1)
        }
        .gesture(DragGesture(minimumDistance: 20).onEnded { v in
            withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) {
                if v.translation.width < -20 { mode = .photo } else if v.translation.width > 20 { mode = .video }
            }
        })
    }
}
