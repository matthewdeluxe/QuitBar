import AppKit
import SwiftUI

/// Renders the menu and settings panes to PNG files and exits.
/// Used to check the UI and to make README screenshots:
///   QUITBAR_SNAPSHOT=/some/dir /Applications/QuitBar.app/Contents/MacOS/QuitBar
@MainActor
enum Snapshot {
    static func runIfRequested(model: AppModel) -> Bool {
        guard let dir = ProcessInfo.processInfo.environment["QUITBAR_SNAPSHOT"] else { return false }
        let out = URL(fileURLWithPath: dir, isDirectory: true)
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        model.popoverVisible = false

        for (appearance, suffix) in [(NSAppearance.Name.aqua, "light"), (.darkAqua, "dark")] {
            model.forceMode = false
            model.confirmingQuitAll = false
            model.selection = Set(model.visibleOrder.dropFirst().prefix(2))
            model.cursor = model.visibleOrder.dropFirst().first
            render(MenuView().environmentObject(model), appearance, out.appendingPathComponent("menu-\(suffix).png"))

            model.selection = []
            model.forceMode = true
            model.confirmingQuitAll = true
            render(MenuView().environmentObject(model), appearance, out.appendingPathComponent("menu-force-\(suffix).png"))
        }
        model.forceMode = false
        model.confirmingQuitAll = false
        render(GeneralPane().environmentObject(model), .aqua, out.appendingPathComponent("settings-general.png"))
        render(AboutPane().environmentObject(model), .aqua, out.appendingPathComponent("settings-about.png"))
        return true
    }

    private static func render<V: View>(_ view: V, _ appearance: NSAppearance.Name, _ url: URL) {
        let host = NSHostingView(rootView: view.environment(\.controlActiveState, .key).background(VisualEffect()))
        host.appearance = NSAppearance(named: appearance)
        let size = host.fittingSize
        host.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: appearance)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
        print("wrote \(url.path) \(Int(size.width))x\(Int(size.height))")
    }
}

private struct VisualEffect: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .popover
        v.state = .active
        return v
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}
