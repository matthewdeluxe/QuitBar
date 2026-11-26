import AppKit
import ServiceManagement
import SwiftUI

/// A snapshot of one running application shown in the list.
struct RunningApp: Identifiable, Equatable {
    let id: pid_t
    let name: String
    let bundleID: String?
    let icon: NSImage?
    let isBackground: Bool
    /// The app the user was last using (QuitBar itself never counts).
    let isCurrent: Bool
    let isHidden: Bool
    let lastActive: Date

    static func == (a: RunningApp, b: RunningApp) -> Bool {
        a.id == b.id && a.name == b.name && a.isCurrent == b.isCurrent
            && a.isHidden == b.isHidden && a.lastActive == b.lastActive && a.isBackground == b.isBackground
    }
}

struct AppSection: Identifiable {
    let id: String
    let title: String?
    let apps: [RunningApp]
    var collapsible = false
    var total = 0
}

enum HotKeyAction: String, CaseIterable, Identifiable {
    case openMenu, quitAll
    var id: String { rawValue }
    var label: String { self == .openMenu ? "Opens the QuitBar menu" : "Quits all apps immediately" }
}

@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()

    /// Seconds a normal quit may take before the row offers Force Quit.
    static let stuckAfter: TimeInterval = 5

    // MARK: Live state
    @Published private(set) var apps: [RunningApp] = []
    @Published var selection: Set<pid_t> = []
    @Published var cursor: pid_t?
    private var anchor: pid_t?
    @Published var searchText = "" { didSet { searchChanged() } }
    @Published var optionHeld = false
    @Published var forceMode = false
    @Published var confirmingQuitAll = false
    @Published var hoveredPID: pid_t?
    @Published private(set) var pendingQuit: [pid_t: Date] = [:]
    @Published private(set) var tick = Date()
    @Published var autoQuitLog: [String] = []
    var popoverVisible = false
    private(set) var frontmostPID: pid_t?

    /// Hooks set by AppDelegate.
    var openSettings: (Int) -> Void = { _ in }
    var closeMenu: () -> Void = {}

    // MARK: Settings (persisted)
    @Published var excluded: Set<String> { didSet { save(); refresh() } }
    @Published var showBackgroundApps: Bool { didSet { save(); refresh() } }
    @Published var backgroundExpanded: Bool { didSet { save() } }
    @Published var autoQuitEnabled: Bool { didSet { save() } }
    @Published var autoQuitMinutes: Int { didSet { save() } }
    @Published var autoQuitSkipsAppsWithWindows: Bool { didSet { save() } }
    @Published var hotKeyEnabled: Bool { didSet { save(); HotKeyManager.shared.setEnabled(hotKeyEnabled) } }
    @Published var hotKeyAction: HotKeyAction { didSet { save() } }
    @Published var confirmQuitAll: Bool { didSet { save() } }
    @Published var showCountInMenuBar: Bool { didSet { save() } }

    /// Effective force flag: the Force switch, flipped while ⌥ is held.
    var isForce: Bool { forceMode != optionHeld }

    private var lastActive: [pid_t: Date] = [:]
    private var observers: [NSObjectProtocol] = []
    private var flagsMonitors: [Any] = []
    private var timers: [Timer] = []
    private let defaults = UserDefaults.standard
    private let me = ProcessInfo.processInfo.processIdentifier

    private init() {
        let d = UserDefaults.standard
        d.register(defaults: [
            "excluded": ["com.apple.finder"],
            "showBackgroundApps": false,
            "backgroundExpanded": false,
            "autoQuitEnabled": false,
            "autoQuitMinutes": 60,
            "autoQuitSkipsAppsWithWindows": false,
            "hotKeyEnabled": true,
            "hotKeyAction": HotKeyAction.openMenu.rawValue,
            "confirmQuitAll": true,
            "showCountInMenuBar": false,
        ])
        excluded = Set(d.stringArray(forKey: "excluded") ?? [])
        showBackgroundApps = d.bool(forKey: "showBackgroundApps")
        backgroundExpanded = d.bool(forKey: "backgroundExpanded")
        autoQuitEnabled = d.bool(forKey: "autoQuitEnabled")
        autoQuitMinutes = max(1, d.integer(forKey: "autoQuitMinutes"))
        autoQuitSkipsAppsWithWindows = d.bool(forKey: "autoQuitSkipsAppsWithWindows")
        hotKeyEnabled = d.bool(forKey: "hotKeyEnabled")
        hotKeyAction = HotKeyAction(rawValue: d.string(forKey: "hotKeyAction") ?? "") ?? .openMenu
        confirmQuitAll = d.bool(forKey: "confirmQuitAll")
        showCountInMenuBar = d.bool(forKey: "showCountInMenuBar")

        let now = Date()
        for app in NSWorkspace.shared.runningApplications {
            lastActive[app.processIdentifier] = app.isActive ? now : (app.launchDate ?? now)
        }
        if let front = NSWorkspace.shared.frontmostApplication, front.processIdentifier != me {
            frontmostPID = front.processIdentifier
        }
        startObserving()
        refresh()
        startTimers()
        HotKeyManager.shared.setEnabled(hotKeyEnabled)
    }

    private func save() {
        defaults.set(Array(excluded).sorted(), forKey: "excluded")
        defaults.set(showBackgroundApps, forKey: "showBackgroundApps")
        defaults.set(backgroundExpanded, forKey: "backgroundExpanded")
        defaults.set(autoQuitEnabled, forKey: "autoQuitEnabled")
        defaults.set(autoQuitMinutes, forKey: "autoQuitMinutes")
        defaults.set(autoQuitSkipsAppsWithWindows, forKey: "autoQuitSkipsAppsWithWindows")
        defaults.set(hotKeyEnabled, forKey: "hotKeyEnabled")
        defaults.set(hotKeyAction.rawValue, forKey: "hotKeyAction")
        defaults.set(confirmQuitAll, forKey: "confirmQuitAll")
        defaults.set(showCountInMenuBar, forKey: "showCountInMenuBar")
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
                        let pid = app.processIdentifier
                        switch name {
                        case NSWorkspace.didTerminateApplicationNotification:
                            self.lastActive[pid] = nil
                            self.pendingQuit[pid] = nil
                            self.selection.remove(pid)
                            if self.frontmostPID == pid { self.frontmostPID = nil }
                        case NSWorkspace.didActivateApplicationNotification:
                            self.lastActive[pid] = Date()
                            if pid != self.me { self.frontmostPID = pid }
                        case NSWorkspace.didDeactivateApplicationNotification,
                             NSWorkspace.didLaunchApplicationNotification:
                            self.lastActive[pid] = Date()
                        default: break
                        }
                    }
                    self.refresh()
                }
            })
        }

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
        let now = Date()
        let list = NSWorkspace.shared.runningApplications.compactMap { app -> RunningApp? in
            let pid = app.processIdentifier
            guard pid != me, !app.isTerminated else { return nil }
            let background: Bool
            switch app.activationPolicy {
            case .regular: background = false
            case .accessory: background = true
            default: return nil
            }
            if background && !showBackgroundApps { return nil }
            let current = pid == frontmostPID
            return RunningApp(
                id: pid,
                name: app.localizedName ?? app.bundleIdentifier ?? "PID \(pid)",
                bundleID: app.bundleIdentifier,
                icon: app.icon,
                isBackground: background,
                isCurrent: current,
                isHidden: app.isHidden,
                lastActive: current ? now : (lastActive[pid] ?? now)
            )
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }

        if list != apps {
            if popoverVisible {
                withAnimation(.easeInOut(duration: 0.25)) { apps = list }
            } else {
                apps = list
            }
        }
        let live = Set(list.map(\.id))
        selection.formIntersection(live)
        pendingQuit = pendingQuit.filter { live.contains($0.key) }
        if let c = cursor, !live.contains(c) { cursor = nil }
    }

    // MARK: Sections and ordering

    func isExcluded(_ app: RunningApp) -> Bool {
        guard let id = app.bundleID else { return false }
        return excluded.contains(id)
    }

    func toggleExcluded(_ app: RunningApp) {
        guard let id = app.bundleID else { return }
        if excluded.contains(id) { excluded.remove(id) } else { excluded.insert(id) }
    }

    var filteredApps: [RunningApp] {
        let q = searchText.trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? apps : apps.filter { $0.name.localizedCaseInsensitiveContains(q) }
    }

    var sections: [AppSection] {
        let f = filteredApps
        var out: [AppSection] = []
        let current = f.filter { $0.isCurrent && !$0.isBackground }
        let others = f.filter { !$0.isBackground && !$0.isCurrent }
        let normal = others.filter { !isExcluded($0) }
        let locked = others.filter { isExcluded($0) }
        let background = f.filter(\.isBackground)
        if !current.isEmpty { out.append(AppSection(id: "current", title: "In Use", apps: current)) }
        if !normal.isEmpty { out.append(AppSection(id: "apps", title: current.isEmpty ? "Apps" : "Other Apps", apps: normal)) }
        if !locked.isEmpty { out.append(AppSection(id: "excluded", title: "Excluded", apps: locked)) }
        if !background.isEmpty {
            let open = backgroundExpanded || !searchText.isEmpty
            out.append(AppSection(id: "background", title: "Background", apps: open ? background : [],
                                  collapsible: true, total: background.count))
        }
        return out
    }

    /// Rows in display order, for keyboard navigation and ⇧-click ranges.
    var visibleOrder: [pid_t] { sections.flatMap { $0.apps.map(\.id) } }

    // MARK: Selection

    func click(_ pid: pid_t, modifiers: NSEvent.ModifierFlags) {
        confirmingQuitAll = false
        let order = visibleOrder
        if modifiers.contains(.command) {
            if selection.contains(pid) { selection.remove(pid) } else { selection.insert(pid) }
            anchor = pid
        } else if modifiers.contains(.shift), let a = anchor,
                  let i = order.firstIndex(of: a), let j = order.firstIndex(of: pid) {
            selection = Set(order[min(i, j)...max(i, j)])
        } else if selection == [pid] {
            selection = []
        } else {
            selection = [pid]
            anchor = pid
        }
        cursor = pid
    }

    func moveCursor(_ delta: Int, extend: Bool) {
        confirmingQuitAll = false
        let order = visibleOrder
        guard !order.isEmpty else { return }
        let index: Int
        if let c = cursor, let i = order.firstIndex(of: c) {
            index = max(0, min(order.count - 1, i + delta))
        } else {
            index = delta > 0 ? 0 : order.count - 1
        }
        let pid = order[index]
        cursor = pid
        if extend, let a = anchor, let i = order.firstIndex(of: a) {
            selection = Set(order[min(i, index)...max(i, index)])
        } else {
            selection = [pid]
            anchor = pid
        }
    }

    func toggleCursorSelection() {
        guard let c = cursor ?? visibleOrder.first else { return }
        cursor = c
        if selection.contains(c) { selection.remove(c) } else { selection.insert(c) }
        anchor = c
    }

    func selectAll() {
        selection = Set(visibleOrder)
        confirmingQuitAll = false
    }

    private func searchChanged() {
        confirmingQuitAll = false
        guard !searchText.isEmpty else { return }
        // Select the first match so "saf" + Return quits Safari.
        let first = visibleOrder.first
        selection = first.map { [$0] } ?? []
        cursor = first
        anchor = first
    }

    /// Escape peels back one layer at a time. Returns false when there was nothing left, so the menu should close.
    func escape() -> Bool {
        if confirmingQuitAll { confirmingQuitAll = false; return true }
        if !searchText.isEmpty { searchText = ""; return true }
        if !selection.isEmpty { selection = []; return true }
        return false
    }

    func menuDidClose() {
        searchText = ""
        confirmingQuitAll = false
        hoveredPID = nil
        selection = []
        cursor = nil
    }

    // MARK: Actions

    /// Return key and the big button: quit the selection, or (after confirming) everything.
    func primaryAction() {
        let force = isForce
        if confirmingQuitAll {
            confirmingQuitAll = false
            quitAll(force: force)
        } else if !selection.isEmpty {
            quit(Array(selection), force: force)
        } else if searchText.isEmpty {
            if confirmQuitAll { confirmingQuitAll = true } else { quitAll(force: force) }
        }
    }

    var primaryTitle: String {
        let verb = isForce ? "Force Quit" : "Quit"
        if confirmingQuitAll { return "\(verb) \(quitAllTargets.count) Apps" }
        if !selection.isEmpty { return selection.count == 1 ? "\(verb) \(selectedNames.first ?? "1 App")" : "\(verb) \(selection.count) Selected" }
        return "\(verb) All (\(quitAllTargets.count))"
    }

    var primaryEnabled: Bool {
        !selection.isEmpty || (searchText.isEmpty && !quitAllTargets.isEmpty)
    }

    private var selectedNames: [String] { apps.filter { selection.contains($0.id) }.map(\.name) }

    func quit(_ pids: [pid_t], force: Bool) {
        for pid in pids {
            guard let app = NSRunningApplication(processIdentifier: pid) else { continue }
            if force {
                app.forceTerminate()
                pendingQuit[pid] = nil
            } else {
                app.terminate()
                pendingQuit[pid] = Date()
            }
        }
        selection.subtract(pids)
        confirmingQuitAll = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.refresh() }
    }

    /// Apps "Quit All" closes: everything not excluded (background apps only if shown).
    var quitAllTargets: [RunningApp] { apps.filter { !isExcluded($0) } }

    func quitAll(force: Bool) {
        refresh()
        quit(quitAllTargets.map(\.id), force: force)
    }

    func quitOthers(force: Bool) {
        refresh()
        quit(quitAllTargets.filter { !$0.isCurrent }.map(\.id), force: force)
    }

    func hideOthers() {
        for app in apps where !app.isCurrent && !app.isBackground {
            NSRunningApplication(processIdentifier: app.id)?.hide()
        }
    }

    func activate(_ app: RunningApp) {
        closeMenu()
        NSRunningApplication(processIdentifier: app.id)?.activate()
    }

    func quitStatus(_ pid: pid_t) -> (pending: Bool, stuck: Bool) {
        guard let started = pendingQuit[pid] else { return (false, false) }
        return (true, tick.timeIntervalSince(started) >= Self.stuckAfter)
    }

    // MARK: Timers (UI tick + Auto Quit)

    private func startTimers() {
        timers.append(Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.popoverVisible || !self.pendingQuit.isEmpty else { return }
                self.tick = Date()
                self.refresh()
            }
        })
        timers.append(Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.runAutoQuit() }
        })
    }

    func runAutoQuit() {
        guard autoQuitEnabled else { return }
        refresh()
        let cutoff = Date().addingTimeInterval(-Double(autoQuitMinutes) * 60)
        for app in apps where !app.isBackground && !app.isCurrent && !isExcluded(app) && app.lastActive < cutoff {
            if autoQuitSkipsAppsWithWindows && hasOnScreenWindows(app.id) { continue }
            NSRunningApplication(processIdentifier: app.id)?.terminate()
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

    static func idleString(since date: Date, now: Date = Date()) -> String {
        let s = Int(now.timeIntervalSince(date))
        if s < 60 { return "now" }
        if s < 3600 { return "\(s / 60)m" }
        if s < 86400 { return "\(s / 3600)h \(s % 3600 / 60)m" }
        return "\(s / 86400)d"
    }
}
