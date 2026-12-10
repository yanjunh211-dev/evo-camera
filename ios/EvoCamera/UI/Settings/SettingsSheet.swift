import SwiftUI

/// 设置面板：调色参数 + 构图开关 + 外观（主题、语言）
struct SettingsSheet: View {
    @ObservedObject var store: CameraStore
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss
    /// 长按版本号弹出的相机诊断
    @State private var diagnostics: String?

    var body: some View {
        let p = settings.palette, tr = settings.tr
        NavigationStack {
            Form {
                Section {
                    sliderRow(tr("strength"), value: $store.params.strength, range: 0...1, percent: true)
                    ForEach(FilterParams.sliders) { s in
                        sliderRow(tr(s.name), value: Binding(get: { store.params[keyPath: s.key] }, set: { store.params[keyPath: s.key] = $0 }), range: s.range)
                    }
                    Button(tr("edReset")) { store.selectPreset(store.presetIndex, restoreStyle: false) }
                        .foregroundStyle(p.accent)
                } header: { Text(tr("adjust")) }

                if CameraService.maxResAvailable {
                    Section {
                        Toggle(isOn: $settings.maxResolution) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(tr("optMaxRes") + " · \(CameraService.lensMaxMP)MP")
                                Text(tr("optMaxResSub")).font(.footnote).foregroundStyle(p.muted)
                            }
                        }
                    } header: { Text(tr("sectCamera")) }
                }

                Section {
                    Toggle(tr("optGrid"), isOn: $settings.showGrid)
                    Toggle(tr("optLevel"), isOn: $settings.showLevel)
                    Toggle(isOn: $settings.aiAutoZoom) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tr("optAutoFrame"))
                            Text(tr("optAutoFrameSub")).font(.footnote).foregroundStyle(p.muted)
                        }
                    }
                } header: { Text(tr("sectCompose")) }

                Section {
                    Picker(tr("theme"), selection: $settings.theme) {
                        Text(tr("light")).tag(AppTheme.light)
                        Text(tr("dark")).tag(AppTheme.dark)
                    }
                    .pickerStyle(.segmented)
                    Picker(tr("language"), selection: $settings.language) {
                        Text("中文").tag(AppLanguage.zh)
                        Text("English").tag(AppLanguage.en)
                    }
                    .pickerStyle(.segmented)
                } header: { Text(tr("sectApp")) }

                Section {
                    if !store.camera.lastPhotoInfo.isEmpty {
                        Text(tr("lastPhotoRes") + " " + store.camera.lastPhotoInfo).font(.footnote).foregroundStyle(p.muted)
                    }
                    Text("Evo Camera \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "") (\(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""))")
                        .font(.footnote).foregroundStyle(p.muted)
                        // 长按版本号：相机诊断（排查用，平时看不到）
                        .onLongPressGesture { store.camera.diagnosticReport { diagnostics = $0 } }
                }
            }
            .scrollContentBackground(.hidden)
            .background(p.bg)
            .tint(p.accent)
            .sheet(item: Binding(get: { diagnostics.map(DiagnosticText.init) }, set: { diagnostics = $0?.text })) { d in
                DiagnosticsView(text: d.text)
            }
            .navigationTitle(tr("settings"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("done")) { dismiss() }.foregroundStyle(p.accent)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(p.bg)
        .preferredColorScheme(settings.theme == .dark ? .dark : .light)
    }

    private func sliderRow(_ name: String, value: Binding<Double>, range: ClosedRange<Double>, percent: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(name)
                Spacer()
                Text(percent ? "\(Int((value.wrappedValue * 100).rounded()))%" : String(format: "%.2f", value.wrappedValue))
                    .font(.system(size: 12).monospacedDigit())
                    .foregroundStyle(settings.palette.muted)
            }
            Slider(value: value, in: range)
        }
    }
}

