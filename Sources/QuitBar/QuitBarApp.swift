import SwiftUI

@main
struct QuitBarApp: App {
    @StateObject private var model = AppModel.shared

    var body: some Scene {
        MenuBarExtra {
            MenuView()
                .environmentObject(model)
        } label: {
            Image(systemName: "xmark.circle")
        }
        .menuBarExtraStyle(.window)

        Window("QuitBar Settings", id: "settings") {
            SettingsView()
                .environmentObject(model)
        }
        .windowResizability(.contentSize)
    }
}
