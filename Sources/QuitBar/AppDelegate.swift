import AppKit
import Carbon.HIToolbox
import Combine
import SwiftUI

/// Owns the menu bar item, the popover, the Settings window and keyboard handling.
/// (AppKit rather than SwiftUI's MenuBarExtra so the popover can be opened from a
/// global shortcut and keyboard input can be handled directly.)
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let model = AppModel.shared
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private var settingsWindow: NSWindow?
    private var keyMonitor: Any?
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        if Snapshot.runIfRequested(model: model) { NSApp.terminate(nil); return }
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.image = MenuBarIcon.image
            button.imagePosition = .imageLeading
            button.target = self
            button.action = #selector(togglePopover)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.toolTip = "QuitBar"
        }

        let host = NSHostingController(rootView: MenuView().environmentObject(model))
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self

        model.openSettings = { [weak self] tab in self?.showSettings(tab: tab) }
        model.closeMenu = { [weak self] in self?.popover.performClose(nil) }

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            MainActor.assumeIsolated { self?.handleKey(event) ?? event }
        }

        model.$apps.combineLatest(model.$showCountInMenuBar)
            .sink { [weak self] apps, show in
                let n = apps.filter { !$0.isBackground }.count
                self?.statusItem.button?.title = show ? " \(n)" : ""
            }
            .store(in: &cancellables)

        HotKeyManager.shared.onTrigger = { [weak self] in
            guard let self else { return }
            switch self.model.hotKeyAction {
            case .openMenu: self.togglePopover()
            case .quitAll: self.model.quitAll(force: false)
            }
        }
    }

    // MARK: Popover

    @objc func togglePopover() {
        if popover.isShown {
            popover.performClose(nil)
            return
        }
        guard let button = statusItem.button else { return }
        model.refresh()
        model.popoverVisible = true
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        NSApp.activate(ignoringOtherApps: true)
        popover.contentViewController?.view.window?.makeKey()
    }

    func popoverDidClose(_ notification: Notification) {
        model.popoverVisible = false
        model.menuDidClose()
        // Hand focus back to whatever the user was using, unless Settings is up.
        if settingsWindow?.isVisible != true, NSApp.isActive, let pid = model.frontmostPID {
            NSRunningApplication(processIdentifier: pid)?.activate()
        }
    }

    // MARK: Keyboard

    private func handleKey(_ event: NSEvent) -> NSEvent? {
        guard popover.isShown, event.window === popover.contentViewController?.view.window else { return event }
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let m = model

        switch Int(event.keyCode) {
        case kVK_UpArrow: m.moveCursor(-1, extend: flags.contains(.shift)); return nil
        case kVK_DownArrow: m.moveCursor(1, extend: flags.contains(.shift)); return nil
        case kVK_Return, kVK_ANSI_KeypadEnter: m.primaryAction(); return nil
        case kVK_Escape:
            if !m.escape() { popover.performClose(nil) }
            return nil
        case kVK_Delete, kVK_ForwardDelete:
            if !m.searchText.isEmpty { m.searchText.removeLast() }
            return nil
        case kVK_Space where m.searchText.isEmpty:
            m.toggleCursorSelection(); return nil
        default: break
        }

        if flags.contains(.command) {
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "a": m.selectAll(); return nil
            case ",": showSettings(tab: 0); return nil
            case "w": popover.performClose(nil); return nil
            default: return event
            }
        }
        if flags.contains(.control) || flags.contains(.option) { return nil }
        if let chars = event.characters, !chars.isEmpty,
           chars.unicodeScalars.allSatisfy({ CharacterSet.alphanumerics.union(.punctuationCharacters).union(.whitespaces).contains($0) }) {
            m.searchText += chars
            return nil
        }
        return event
    }

    // MARK: Settings window

    func showSettings(tab: Int) {
        if settingsWindow == nil {
            let tabs = NSTabViewController()
            tabs.tabStyle = .toolbar
            func pane<V: View>(_ view: V, _ label: String, _ symbol: String) -> NSTabViewItem {
                let vc = NSHostingController(rootView: view.environmentObject(model))
                vc.sizingOptions = .preferredContentSize
                let item = NSTabViewItem(viewController: vc)
                item.label = label
                item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
                return item
            }
            tabs.addTabViewItem(pane(GeneralPane(), "General", "gearshape"))
            tabs.addTabViewItem(pane(AutoQuitPane(), "Auto Quit", "timer"))
            tabs.addTabViewItem(pane(ExclusionsPane(), "Exclusions", "lock"))
            tabs.addTabViewItem(pane(AboutPane(), "About", "info.circle"))
            let window = NSWindow(contentViewController: tabs)
            window.styleMask = [.titled, .closable]
            window.toolbarStyle = .preference
            window.isReleasedWhenClosed = false
            settingsWindow = window
        }
        if let tabs = settingsWindow?.contentViewController as? NSTabViewController {
            tabs.selectedTabViewItemIndex = tab
        }
        settingsWindow?.center()
        settingsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        if popover.isShown { popover.performClose(nil) }
    }
}

/// Small one-colour version of the app icon: a window with an ✕.
enum MenuBarIcon {
    static let image: NSImage = {
        let img = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            let window = NSBezierPath(roundedRect: NSRect(x: 1.75, y: 2.75, width: 14.5, height: 12.5), xRadius: 3, yRadius: 3)
            window.lineWidth = 1.5
            NSColor.black.setStroke()
            window.stroke()
            let bar = NSBezierPath()
            bar.move(to: NSPoint(x: 1.75, y: 11.75)); bar.line(to: NSPoint(x: 16.25, y: 11.75))
            bar.lineWidth = 1.2
            bar.stroke()
            let x = NSBezierPath()
            x.move(to: NSPoint(x: 6.5, y: 5)); x.line(to: NSPoint(x: 11.5, y: 9.75))
            x.move(to: NSPoint(x: 6.5, y: 9.75)); x.line(to: NSPoint(x: 11.5, y: 5))
            x.lineWidth = 1.6
            x.lineCapStyle = .round
            x.stroke()
            return true
        }
        img.isTemplate = true
        img.accessibilityDescription = "QuitBar"
        return img
    }()
}
