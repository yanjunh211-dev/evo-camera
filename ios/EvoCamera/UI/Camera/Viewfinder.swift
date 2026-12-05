import SwiftUI

/// 取景区域：相机画面 + 网格 / 水平仪 + AI 构图动效 + 提示 + 镜头按钮
struct Viewfinder: View {
    @ObservedObject var store: CameraStore
    @ObservedObject private var camera: CameraService
    @ObservedObject private var motion: MotionManager
    @EnvironmentObject private var settings: AppSettings
    @State private var pinchBase: CGFloat?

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
                    store.tapViewfinder(at: CGPoint(x: v.location.x / geo.size.width, y: v.location.y / geo.size.height))
                }
            )
            .simultaneousGesture(
                MagnifyGesture()
                    .onChanged { v in
                        let base = pinchBase ?? camera.zoom
                        if pinchBase == nil { pinchBase = base; camera.setPinching(true) }
                        camera.setZoom(base * v.magnification)
                    }
                    .onEnded { _ in pinchBase = nil; camera.setPinching(false) }
            )
            .overlay(alignment: .top) { hud }
            .overlay(alignment: .bottom) {
                LensButtons(camera: camera, motion: motion)
                    .padding(.bottom, store.openPanel == .none ? 14 : 70)
            }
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

/// 镜头按钮：0.5 / 1 / 2 / 5，当前镜头显示实际倍数
struct LensButtons: View {
    @ObservedObject var camera: CameraService
    @ObservedObject var motion: MotionManager

    var body: some View {
        let stops = camera.lensStops
        let active = stops.last(where: { camera.zoom >= $0 - 0.05 }) ?? stops.first ?? 1
        HStack(spacing: 6) {
            ForEach(stops, id: \.self) { s in
                let on = s == active
                Button { Haptics.tap(); camera.setZoom(s, ramp: true) } label: {
                    Text(on ? Self.fmt(camera.zoom) + "×" : Self.fmt(s))
                        .font(.system(size: on ? 12 : 11, weight: .bold))
                        .foregroundStyle(on ? Color(hex: 0x1F1E1B) : .white)
                        .frame(minWidth: on ? 40 : 34, minHeight: 34)
                        .padding(.horizontal, on ? 4 : 0)
                        .background(on ? Color.white.opacity(0.9) : Color.black.opacity(0.25), in: Capsule())
                        .rotatesWithDevice(motion)
                }
            }
        }
        .padding(4)
        .background(Color(hex: 0x141412, opacity: 0.45), in: Capsule())
        .opacity(stops.count > 1 ? 1 : 0)
    }

    static func fmt(_ z: CGFloat) -> String {
        let v = (z * 10).rounded() / 10
        if v < 1 { return String(format: ".%d", Int((v * 10).rounded())) }
        return v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v)
    }
}
