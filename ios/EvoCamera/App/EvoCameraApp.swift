import SwiftUI

@main
struct EvoCameraApp: App {
    @StateObject private var settings = AppSettings()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(settings)
                .preferredColorScheme(settings.theme == .dark ? .dark : .light)
                .statusBarHidden(true)
        }
    }
}
