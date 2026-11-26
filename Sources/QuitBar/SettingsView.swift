import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        TabView {
            general.tabItem { Label("General", systemImage: "gearshape") }
            autoQuit.tabItem { Label("Auto Quit", systemImage: "timer") }
            exclusions.tabItem { Label("Exclusions", systemImage: "lock") }
        }
        .frame(width: 460, height: 380)
        .padding()
    }

    private var general: some View {
        Form {
            Toggle("Launch at login", isOn: Binding(
                get: { model.launchAtLogin }, set: { model.launchAtLogin = $0 }))
            Toggle("Show background (menu bar) apps in the list", isOn: $model.showBackgroundApps)
            Toggle("Confirm before Quit All", isOn: $model.confirmQuitAll)
            Toggle("Global shortcut \(HotKeyManager.displayString) quits all apps", isOn: $model.hotKeyEnabled)
            Section {
                Text("Hold ⌥ Option in the menu to switch between Quit and Force Quit. Regular quit lets apps ask you to save unsaved work; Force Quit does not.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private var autoQuit: some View {
        Form {
            Toggle("Automatically quit unused apps", isOn: $model.autoQuitEnabled)
            Stepper(value: $model.autoQuitMinutes, in: 1...1440, step: model.autoQuitMinutes < 15 ? 1 : 5) {
                Text("Quit after \(model.autoQuitMinutes) minutes without being used")
            }
            .disabled(!model.autoQuitEnabled)
            Toggle("Skip apps that have visible windows", isOn: $model.autoQuitSkipsAppsWithWindows)
                .disabled(!model.autoQuitEnabled)
            Section("Recent activity") {
                if model.autoQuitLog.isEmpty {
                    Text("Nothing auto-quit yet this session").foregroundStyle(.secondary)
                } else {
                    ForEach(model.autoQuitLog, id: \.self) { Text($0).font(.caption.monospaced()) }
                }
            }
            Text("Excluded apps, background apps and the frontmost app are never auto-quit. Apps are asked to quit normally, so unsaved work will prompt.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
    }

    private var exclusions: some View {
        VStack(alignment: .leading) {
            Text("These apps are never closed by Quit All, Quit Others, the global shortcut or Auto Quit.")
                .font(.caption).foregroundStyle(.secondary)
            List {
                ForEach(model.excluded.sorted(), id: \.self) { id in
                    HStack {
                        ExcludedAppLabel(bundleID: id)
                        Spacer()
                        Button { model.excluded.remove(id) } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.borderless)
                    }
                }
            }
            HStack {
                Menu("Add Running App") {
                    ForEach(model.apps.filter { $0.bundleID != nil && !model.isExcluded($0) }) { app in
                        Button(app.name) { model.excluded.insert(app.bundleID!) }
                    }
                }
                .fixedSize()
                Button("Choose App…") { chooseApp() }
            }
        }
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            if let id = Bundle(url: url)?.bundleIdentifier { model.excluded.insert(id) }
        }
    }
}

struct ExcludedAppLabel: View {
    let bundleID: String
    var body: some View {
        let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
        HStack {
            if let url {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 18, height: 18)
            }
            VStack(alignment: .leading) {
                Text(url?.deletingPathExtension().lastPathComponent ?? bundleID)
                Text(bundleID).font(.caption2).foregroundStyle(.secondary)
            }
        }
    }
}
