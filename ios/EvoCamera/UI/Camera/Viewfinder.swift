import SwiftUI

/// 取景区域：相机画面 + 网格 / 水平仪 + AI 构图动效 + 提示 + 对焦框 + 变焦
struct Viewfinder: View {
    @ObservedObject var store: CameraStore
    @ObservedObject private var camera: CameraService
    @ObservedObject private var motion: MotionManager
    @EnvironmentObject private var settings: AppSettings
    @State private var pinchBase: CGFloat?
    /// 点按对焦的位置（点）；nil = 不显示对焦框
    @State private var focusPoint: CGPoint?
    @State private var focusID = 0
    @State private var focusDimmed = false
    /// 正在上下拖动调亮度：开始拖时的曝光补偿
    @State private var evDragStart: Double?
    @State private var focusTimer: Task<Void, Never>?

    init(store: CameraStore) {
        self.store = store
        camera = store.camera
        motion = store.motion
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                CameraPreview(view: store.preview)
                if settings.showGrid { GridOverlay() }
                CompositionLayer(composition: store.composition)
                if settings.showLevel, let t = motion.tilt, abs(t) < 30, motion.uiRotation == 0 { LevelIndicator(tilt: t) }
                Color.black.opacity(store.shutterBlink ? 0.85 : 0).allowsHitTesting(false)
                    .animation(.easeOut(duration: 0.12), value: store.shutterBlink)
            }
            .contentShape(Rectangle())
            .gesture(
                SpatialTapGesture().onEnded { v in
                    let p = CGPoint(x: v.location.x / geo.size.width, y: v.location.y / geo.size.height)
                    if store.tapViewfinder(at: p) { showFocus(at: v.location) } else { hideFocus() }
                }
            )
            .simultaneousGesture(
                MagnifyGesture()
                    .onChanged { v in
                        let base = pinchBase ?? camera.zoom
                        if pinchBase == nil {
                            pinchBase = base
                            camera.setPinching(true)
                            // 双指变焦时手指也会上下动，别当成调亮度
                            if let s = evDragStart { store.ev = s; evDragStart = nil }
                        }
                        camera.setZoom(base * v.magnification)
                    }
                    .onEnded { _ in pinchBase = nil; camera.setPinching(false) }
            )
            .simultaneousGesture(exposureDrag)
            .overlay {
                if let p = focusPoint {
                    FocusIndicator(point: p, ev: store.ev, adjusting: evDragStart != nil, dimmed: focusDimmed,
                                   width: geo.size.width, color: settings.palette.accent)
                        .id(focusID)
                        .transition(.opacity)
                }
            }
            .overlay(alignment: .top) { hud }
            .overlay(alignment: .bottom) {
                // 面板打开时整个往上让开面板
                ZoomControl(camera: camera, motion: motion, width: geo.size.width, accent: settings.palette.accent)
                    .padding(.bottom, store.openPanel.fromBottom ? 56 : 0)
            }
            .onReceive(camera.focusReset) { _ in hideFocus() }
            .onChange(of: camera.position) { _, _ in hideFocus() }
            .overlay {
                if let n = store.countdown {
                    Text("\(n)").font(.system(size: 96, weight: .light)).foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.4), radius: 8)
                        .rotatesWithDevice(motion)
                }
            }
            .overlay {
                if let msg = store.toast {
                    Text(msg)
                        .font(.system(size: 14, weight: .semibold))
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(.ultraThinMaterial, in: Capsule())
                        .transition(.opacity)
                        .rotatesWithDevice(motion)
                        .allowsHitTesting(false)
                }
            }
            .animation(.easeOut(duration: 0.2), value: store.toast)
        }
        .clipped()
        .background(Color.black)
    }

    // MARK: 对焦框 + 小太阳

    /// 对焦框出来后，在取景框里上下拖：往上变亮、往下变暗（和工具栏的曝光补偿是同一个值）
    private var exposureDrag: some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { v in
                guard focusPoint != nil, pinchBase == nil else { return }
                if evDragStart == nil {
                    guard abs(v.translation.height) > abs(v.translation.width) else { return }
                    evDragStart = store.ev
                    focusTimer?.cancel()
                    focusDimmed = false
                }
                let ev = clamp((evDragStart ?? 0) - Double(v.translation.height / FocusIndicator.pointsPerEV), -2, 2)
                let stepped = (ev * 10).rounded() / 10
                if stepped != store.ev {
                    if stepped == 0 || (stepped > 0) != (store.ev > 0) { Haptics.tap() }
                    store.ev = stepped
                }
            }
            .onEnded { _ in
                guard evDragStart != nil else { return }
                evDragStart = nil
                scheduleFocusFade()
            }
    }

    private func showFocus(at p: CGPoint) {
        withAnimation(.easeOut(duration: 0.12)) {
            focusPoint = p
            focusID += 1
            focusDimmed = false
        }
        scheduleFocusFade()
    }

    private func hideFocus() {
        focusTimer?.cancel()
        evDragStart = nil
        withAnimation(.easeOut(duration: 0.2)) { focusPoint = nil }
    }

    /// 2 秒没动就变淡，再过一会儿收起（画面变化很大时系统也会让它收起，见 camera.focusReset）
    private func scheduleFocusFade() {
        focusTimer?.cancel()
        focusTimer = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !Task.isCancelled else { return }
            focusDimmed = true
            try? await Task.sleep(nanoseconds: 6_000_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.3)) { focusPoint = nil }
        }
    }

    @ViewBuilder private var hud: some View {
        VStack(spacing: 8) {
            if store.isRecording {
                HStack(spacing: 6) {
                    Circle().fill(Color.red).frame(width: 8, height: 8)
                    Text(String(format: "%02d:%02d", store.recordSeconds / 60, store.recordSeconds % 60))
                        .font(.system(size: 14, weight: .semibold).monospacedDigit())
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(Color.black.opacity(0.45), in: Capsule())
            }
            CompositionHUD(composition: store.composition)
        }
        .padding(.top, 12)
        .rotatesWithDevice(motion)
    }
}

/// AI 构图动效层。单独观察 composition，构图状态变化时只重画这一层，不连累整个取景区。
private struct CompositionLayer: View {
    @ObservedObject var composition: CompositionController
    var body: some View {
        if composition.enabled { CompositionOverlay(composition: composition) }
    }
}

/// AI 构图的提示条和按钮（同上，单独观察）
private struct CompositionHUD: View {
    @ObservedObject var composition: CompositionController
    var body: some View {
        if composition.enabled {
            HintPill(hint: composition.hint)
            PlanBar(composition: composition)
        }
    }
}

/// 三分线网格
struct GridOverlay: View {
    var body: some View {
        Canvas { ctx, size in
            var path = Path()
            for i in 1...2 {
                let x = size.width * CGFloat(i) / 3, y = size.height * CGFloat(i) / 3
                path.move(to: CGPoint(x: x, y: 0)); path.addLine(to: CGPoint(x: x, y: size.height))
                path.move(to: CGPoint(x: 0, y: y)); path.addLine(to: CGPoint(x: size.width, y: y))
            }
            ctx.stroke(path, with: .color(.white.opacity(0.35)), lineWidth: 0.7)
        }
        .allowsHitTesting(false)
    }
}

/// 水平仪：中间一条线，扶正后变绿
struct LevelIndicator: View {
    let tilt: Double
    var body: some View {
        let level = abs(tilt) < 1
        ZStack {
            Capsule().fill(level ? AIColors.ok : Color.white.opacity(0.85))
                .frame(width: 90, height: 1.5)
                .rotationEffect(.degrees(level ? 0 : -tilt))
            HStack(spacing: 100) {
                Capsule().fill(Color.white.opacity(0.6)).frame(width: 14, height: 1.5)
                Capsule().fill(Color.white.opacity(0.6)).frame(width: 14, height: 1.5)
            }
        }
        .animation(.easeOut(duration: 0.12), value: tilt)
        .allowsHitTesting(false)
    }
}
