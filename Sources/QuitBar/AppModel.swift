import AppKit
import Combine
import ServiceManagement

/// A snapshot of one running application shown in the list.
struct RunningApp: Identifiable, Hashable {
    let id: pid_t
    let name: String
    let bundleID: String?
    let icon: NSImage?
    let isBackground: Bool
    let isActive: Bool
    let isHidden: Bool
    let lastActive: Date

    static func == (a: RunningApp, b: RunningApp) -> Bool {
        a.id == b.id && a.isActive == b.isActive && a.isHidden == b.isHidden && a.lastActive == b.lastActive
    }
    func hash(into h: inout Hasher) { h.combine(id) }
}

@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()

    // MARK: Published state
    @Published private(set) var apps: [RunningApp] = []
    @Published var selection: Set<pid_t> = []
    @Published var optionHeld = false
    @Published var forceMode = false
    @Published var confirmingQuitAll = false
    @Published var hoveredPID: pid_t?

    // MARK: Settings (persisted)
    @Published var excluded: Set<String> { didSet { save(); refresh() } }
    @Published var showBackgroundApps: Bool { didSet { save(); refresh() } }
    @Published var autoQuitEnabled: Bool { didSet { save() } }
    @Published var autoQuitMinutes: Int { didSet { save() } }
    @Published var autoQuitSkipsAppsWithWindows: Bool { didSet { save() } }
    @Published var hotKeyEnabled: Bool { didSet { save(); HotKeyManager.shared.setEnabled(hotKeyEnabled) } }
    @Published var confirmQuitAll: Bool { didSet { save() } }
    @Published var autoQuitLog: [String] = []

    /// Effective force flag: the Force toggle in the UI, flipped by holding Option.
    var isForce: Bool { forceMode != optionHeld }

    private var lastActive: [pid_t: Date] = [:]
    private var observers: [NSObjectProtocol] = []
    private var flagsMonitors: [Any] = []
    private var autoQuitTimer: Timer?
    private let defaults = UserDefaults.standard

    private init() {
        let d = UserDefaults.standard
        d.register(defaults: [
            "excluded": ["com.apple.finder"],
            "showBackgroundApps": false,
            "autoQuitEnabled": false,
            "autoQuitMinutes": 60,
            "autoQuitSkipsAppsWithWindows": false,
            "hotKeyEnabled": true,
            "confirmQuitAll": true,
        ])
        excluded = Set(d.stringArray(forKey: "excluded") ?? [])
        showBackgroundApps = d.bool(forKey: "showBackgroundApps")
        autoQuitEnabled = d.bool(forKey: "autoQuitEnabled")
        autoQuitMinutes = max(1, d.integer(forKey: "autoQuitMinutes"))
        autoQuitSkipsAppsWithWindows = d.bool(forKey: "autoQuitSkipsAppsWithWindows")
        hotKeyEnabled = d.bool(forKey: "hotKeyEnabled")
        confirmQuitAll = d.bool(forKey: "confirmQuitAll")

        let now = Date()
        for app in NSWorkspace.shared.runningApplications {
            lastActive[app.processIdentifier] = app.isActive ? now : (app.launchDate ?? now)
        }
        startObserving()
        refresh()
        startAutoQuitTimer()
        HotKeyManager.shared.onTrigger = { [weak self] in self?.quitAll(force: false) }
        HotKeyManager.shared.setEnabled(hotKeyEnabled)
    }

    private func save() {
        defaults.set(Array(excluded).sorted(), forKey: "excluded")
        defaults.set(showBackgroundApps, forKey: "showBackgroundApps")
        defaults.set(autoQuitEnabled, forKey: "autoQuitEnabled")
        defaults.set(autoQuitMinutes, forKey: "autoQuitMinutes")
        defaults.set(autoQuitSkipsAppsWithWindows, forKey: "autoQuitSkipsAppsWithWindows")
        defaults.set(hotKeyEnabled, forKey: "hotKeyEnabled")
        defaults.set(confirmQuitAll, forKey: "confirmQuitAll")
    }

    // MARK: Observing the workspace

    private func startObserving() {
        let nc = NSWorkspace.shared.notificationCenter
        let names: [Notification.Name] = [
            NSWorkspace.didLaunchApplicationNotification,
            NSWorkspace.didTerminateApplicationNotification,
            NSWorkspace.didActivateApplicationNotification,
            NSWorkspace.didDeactivateApplicationNotification,
            NSWorkspace.didHideApplicationNotification,
            NSWorkspace.didUnhideApplicationNotification,
        ]
        for name in names {
            observers.append(nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                MainActor.assumeIsolated {
                    guard let self else { return }
                    if let app {
                        switch name {
                        case NSWorkspace.didTerminateApplicationNotification:
                            self.lastActive[app.processIdentifier] = nil
                            self.selection.remove(app.processIdentifier)
                        case NSWorkspace.didActivateApplicationNotification,
                             NSWorkspace.didDeactivateApplicationNotification,
                             NSWorkspace.didLaunchApplicationNotification:
                            self.lastActive[app.processIdentifier] = Date()
                        default: break
                        }
                    }
                    self.refresh()
                }
            })
        }

        // Track the Option key both while our popover is key and globally.
        let handler: (NSEvent) -> Void = { [weak self] event in
            let held = event.modifierFlags.contains(.option)
            MainActor.assumeIsolated {
                if self?.optionHeld != held { self?.optionHeld = held }
            }
        }
        if let m = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged, handler: { handler($0); return $0 }) {
            flagsMonitors.append(m)
        }
        if let m = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged, handler: handler) {
            flagsMonitors.append(m)
        }
    }

    func refresh() {
        let me = ProcessInfo.processInfo.processIdentifier
        let now = Date()
        let list = NSWorkspace.shared.runningApplications.compactMap { app -> RunningApp? in
            guard app.processIdentifier != me, !app.isTerminated else { return nil }
            let background: Bool
            switch app.activationPolicy {
            case .regular: background = false
            case .accessory: background = true
            default: return nil
            }
            if background && !showBackgroundApps { return nil }
            return RunningApp(
                id: app.processIdentifier,
                name: app.localizedName ?? app.bundleIdentifier ?? "PID \(app.processIdentifier)",
                bundleID: app.bundleIdentifier,
                icon: app.icon,
                isBackground: background,
                isActive: app.isActive,
                isHidden: app.isHidden,
                lastActive: app.isActive ? now : (lastActive[app.processIdentifier] ?? now)
            )
        }
        .sorted { ($0.isBackground ? 1 : 0, $0.name.lowercased()) < ($1.isBackground ? 1 : 0, $1.name.lowercased()) }

        if list != apps { apps = list }
        selection.formIntersection(Set(list.map(\.id)))
    }

    // MARK: Helpers

    func isExcluded(_ app: RunningApp) -> Bool {
        guard let id = app.bundleID else { return false }
        return excluded.contains(id)
    }

    func toggleExcluded(_ app: RunningApp) {
        guard let id = app.bundleID else { return }
        if excluded.contains(id) { excluded.remove(id) } else { excluded.insert(id) }
    }

    private func nsApp(_ pid: pid_t) -> NSRunningApplication? {
        NSRunningApplication(processIdentifier: pid)
    }

    // MARK: Actions

    func quit(_ pids: some Sequence<pid_t>, force: Bool) {
        for pid in pids {
            guard let app = nsApp(pid) else { continue }
            if force { app.forceTerminate() } else { app.terminate() }
        }
        selection.removeAll()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.refresh() }
    }

    /// Apps that "Quit All" would close (everything not excluded; background apps only if shown).
    var quitAllTargets: [RunningApp] { apps.filter { !isExcluded($0) } }

    func quitAll(force: Bool) {
        refresh()
        quit(quitAllTargets.map(\.id), force: force)
    }

    func quitOthers(force: Bool) {
        refresh()
        quit(quitAllTargets.filter { !$0.isActive }.map(\.id), force: force)
    }

    func quitSelected(force: Bool) {
        quit(selection, force: force)
    }

    func hideOthers() {
        for app in apps where !app.isActive && !app.isBackground {
            nsApp(app.id)?.hide()
        }
    }

    func activate(_ app: RunningApp) {
        nsApp(app.id)?.activate()
    }

    // MARK: Auto Quit

    private func startAutoQuitTimer() {
        autoQuitTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.runAutoQuit() }
        }
    }

    func runAutoQuit() {
        guard autoQuitEnabled else { return }
        refresh()
        let cutoff = Date().addingTimeInterval(-Double(autoQuitMinutes) * 60)
        for app in apps where !app.isBackground && !app.isActive && !isExcluded(app) && app.lastActive < cutoff {
            if autoQuitSkipsAppsWithWindows && hasOnScreenWindows(app.id) { continue }
            nsApp(app.id)?.terminate()
            let stamp = Date().formatted(date: .omitted, time: .shortened)
            autoQuitLog.insert("\(stamp)  Auto-quit \(app.name)", at: 0)
            if autoQuitLog.count > 50 { autoQuitLog.removeLast() }
        }
    }

    private func hasOnScreenWindows(_ pid: pid_t) -> Bool {
        guard let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return false }
        return info.contains { ($0[kCGWindowOwnerPID as String] as? pid_t) == pid && ($0[kCGWindowLayer as String] as? Int) == 0 }
    }

    // MARK: Launch at login

    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            objectWillChange.send()
            do {
                if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                NSLog("QuitBar: launch-at-login change failed: \(error)")
            }
        }
    }
}
