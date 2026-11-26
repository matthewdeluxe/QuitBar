import SwiftUI
import UniformTypeIdentifiers

private let paneSize = CGSize(width: 480, height: 400)

struct GeneralPane: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Form {
            Section {
                Toggle("Launch at login", isOn: Binding(
                    get: { model.launchAtLogin }, set: { model.launchAtLogin = $0 }))
                Toggle("Show app count in the menu bar", isOn: $model.showCountInMenuBar)
                Toggle("Show background (menu bar) apps", isOn: $model.showBackgroundApps)
                Toggle("Confirm before Quit All", isOn: $model.confirmQuitAll)
            }
            Section("Global shortcut") {
                Toggle("Enable \(HotKeyManager.displayString)", isOn: $model.hotKeyEnabled)
                Picker("Shortcut", selection: $model.hotKeyAction) {
                    ForEach(HotKeyAction.allCases) { Text($0.label).tag($0) }
                }
                .disabled(!model.hotKeyEnabled)
            }
            Section {
                Text("Hold ⌥ Option in the menu to switch between Quit and Force Quit. A normal quit lets apps ask you to save your work; Force Quit does not.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: paneSize.width, height: paneSize.height)
    }
}

struct AutoQuitPane: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Form {
            Section {
                Toggle("Automatically quit unused apps", isOn: $model.autoQuitEnabled)
                Stepper(value: $model.autoQuitMinutes, in: 1...1440, step: model.autoQuitMinutes < 15 ? 1 : 5) {
                    Text("Quit after \(model.autoQuitMinutes) minutes without being used")
                }
                .disabled(!model.autoQuitEnabled)
                Toggle("Skip apps that have visible windows", isOn: $model.autoQuitSkipsAppsWithWindows)
                    .disabled(!model.autoQuitEnabled)
            } footer: {
                Text("Excluded apps, background apps and the app you're using are never auto-quit. Apps are asked to quit normally, so unsaved work will prompt.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Recent activity") {
                if model.autoQuitLog.isEmpty {
                    Text("Nothing auto-quit yet this session").foregroundStyle(.secondary)
                } else {
                    ForEach(model.autoQuitLog, id: \.self) { Text($0).font(.caption.monospaced()) }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: paneSize.width, height: paneSize.height)
    }
}

struct ExclusionsPane: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("These apps are never closed by Quit All, Quit Others, the global shortcut or Auto Quit.")
                .font(.caption).foregroundStyle(.secondary)
            List {
                ForEach(model.excluded.sorted(), id: \.self) { id in
                    HStack {
                        ExcludedAppLabel(bundleID: id)
                        Spacer()
                        Button { model.excluded.remove(id) } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.borderless)
                            .help("Remove")
                    }
                }
            }
            .listStyle(.bordered(alternatesRowBackgrounds: true))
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
        .padding(20)
        .frame(width: paneSize.width, height: paneSize.height)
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
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 20, height: 20)
            }
            VStack(alignment: .leading) {
                Text(url?.deletingPathExtension().lastPathComponent ?? bundleID)
                Text(bundleID).font(.caption2).foregroundStyle(.secondary)
            }
        }
    }
}

struct AboutPane: View {
    private var version: String {
        let info = Bundle.main.infoDictionary
        let v = info?["CFBundleShortVersionString"] as? String ?? "dev"
        let b = info?["CFBundleVersion"] as? String ?? "0"
        return "Version \(v) (\(b))"
    }

    var body: some View {
        VStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 112, height: 112)
            Text("QuitBar").font(.system(size: 22, weight: .semibold))
            Text(version).foregroundStyle(.secondary)
            Text("Quit one, some or all of your apps from the menu bar.")
                .multilineTextAlignment(.center)
            Text("Free and open source under the MIT License.").font(.caption).foregroundStyle(.secondary)
            Link("github.com/matthewdeluxe/QuitBar", destination: URL(string: "https://github.com/matthewdeluxe/QuitBar")!)
        }
        .padding(24)
        .frame(width: paneSize.width, height: paneSize.height)
    }
}
