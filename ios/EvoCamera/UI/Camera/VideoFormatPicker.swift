import SwiftUI

extension CameraService {
    /// 界面上显示的录像格式：用户刚选的（相机还在换格式时也马上显示），当前镜头不支持就显示相机实际用的
    func shownVideoFormat(preferred id: String) -> VideoFormat? {
        if let p = VideoFormat(id: id), videoOptions.contains(p) { return p }
        return videoFormat
    }
}

/// 录像格式按钮：右上角一个小方块，上面分辨率、下面帧率（比如 4K / 60）。
/// 横拿手机时只转里面的字，方块大小不变，不会伸到取景框里。点一下在取景框右上角弹出选择
struct VideoFormatBadge: View {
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
        let p = settings.palette
        let open = store.openPanel == .videoFormat
        if let f = camera.shownVideoFormat(preferred: settings.videoFormat), camera.videoOptions.count > 1 {
            Button { Haptics.tap(); store.togglePanel(.videoFormat) } label: {
                VStack(spacing: -1) {
                    Text(f.resolution).font(.system(size: 13, weight: .bold))
                    Text("\(f.fps)").font(.system(size: 10, weight: .semibold).monospacedDigit())
                }
                .foregroundStyle(open ? p.accent : p.fg)
                .rotatesWithDevice(motion)
                .frame(width: 36, height: 36)
                .background(p.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(open ? p.accent : p.line, lineWidth: 1))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(store.isRecording)
            .opacity(store.isRecording ? 0.45 : 1)
            .accessibilityLabel(settings.tr("videoFormat"))
        }
    }
}

/// 录像格式选择：取景框右上角弹出的小卡片。第一排分辨率（HD / 4K），第二排帧率，
/// 只列出当前镜头真正支持的。横拿手机时每个按钮里的字跟着转
struct VideoFormatPanel: View {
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
        let p = settings.palette
        let options = camera.videoOptions
        if store.openPanel == .videoFormat, store.captureMode == .video,
           let current = camera.shownVideoFormat(preferred: settings.videoFormat) {
            let heights = Array(Set(options.map(\.height))).sorted()
            let rates = options.filter { $0.height == current.height }.map(\.fps)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    ForEach(heights, id: \.self) { h in
                        chip(VideoFormat(height: h, fps: current.fps).resolution, on: h == current.height) {
                            select(Self.pick(height: h, near: current.fps, in: options))
                        }
                    }
                }
                HStack(spacing: 6) {
                    ForEach(rates, id: \.self) { r in
                        chip("\(r)", on: r == current.fps) { select(VideoFormat(height: current.height, fps: r)) }
                    }
                }
            }
            .padding(10)
            .background(p.surface.opacity(0.96), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .shadow(color: .black.opacity(0.14), radius: 8, y: 2)
            .padding(8)
            .transition(.opacity.combined(with: .scale(scale: 0.92, anchor: .topTrailing)))
        }
    }

    private func select(_ f: VideoFormat?) {
        guard let f else { return }
        settings.videoFormat = f.id
    }

    /// 换分辨率时帧率尽量不变；那个分辨率没有这个帧率，就取比它低里最高的，再不行取最低的
    private static func pick(height h: Int, near fps: Int, in options: [VideoFormat]) -> VideoFormat? {
        let same = options.filter { $0.height == h }
        return same.first { $0.fps == fps } ?? same.filter { $0.fps < fps }.max { $0.fps < $1.fps } ?? same.first
    }

    private func chip(_ text: String, on: Bool, action: @escaping () -> Void) -> some View {
        let p = settings.palette
        return Button { Haptics.tap(); action() } label: {
            Text(text)
                .font(.system(size: 13, weight: .semibold).monospacedDigit())
                .foregroundStyle(on ? Color.white : p.fg)
                .rotatesWithDevice(motion)
                .frame(width: 46, height: 36)
                .background(on ? p.accent : p.chip, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
