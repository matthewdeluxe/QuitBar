import SwiftUI

struct MenuView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.openWindow) private var openWindow

    private var verb: String { model.isForce ? "Force Quit" : "Quit" }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            appList
            Divider()
            actions
            Divider()
            footer
        }
        .frame(width: 320)
        .onAppear { model.refresh() }
    }

    // MARK: Sections

    private var header: some View {
        HStack {
            Text("Running Apps").font(.headline)
            Text("\(model.apps.count)")
                .font(.caption).foregroundStyle(.secondary)
                .padding(.horizontal, 6).padding(.vertical, 1)
                .background(.quaternary, in: Capsule())
            Spacer()
            Toggle(isOn: $model.forceMode) {
                Text("Force").font(.caption)
            }
            .toggleStyle(.switch).controlSize(.mini)
            .help("Force quit instead of asking apps to quit. Hold ⌥ to flip temporarily.")
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
    }

    private var appList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                if model.apps.isEmpty {
                    Text("No apps running").foregroundStyle(.secondary).padding()
                }
                ForEach(model.apps) { app in
                    AppRow(app: app)
                }
            }
            .padding(.vertical, 4)
        }
        // The MenuBarExtra window sizes to its content, and a ScrollView has no
        // ideal height, so give it an explicit one (rows are a fixed height).
        .frame(height: min(CGFloat(max(model.apps.count, 1)) * AppRow.height + 8, 420))
    }

    private var actions: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                Button {
                    model.quitSelected(force: model.isForce)
                } label: {
                    Text(model.selection.isEmpty ? "\(verb) Selected" : "\(verb) \(model.selection.count) Selected")
                        .frame(maxWidth: .infinity)
                }
                .disabled(model.selection.isEmpty)

                Button {
                    if model.confirmQuitAll { model.confirmingQuitAll = true } else { model.quitAll(force: model.isForce) }
                } label: {
                    Text("\(verb) All").frame(maxWidth: .infinity)
                }
                .tint(model.isForce ? .red : .accentColor)
                .buttonStyle(.borderedProminent)
                .disabled(model.quitAllTargets.isEmpty)
            }
            HStack(spacing: 6) {
                Button { model.quitOthers(force: model.isForce) } label: {
                    Text("\(verb) Others").frame(maxWidth: .infinity)
                }
                .help("Quit everything except the frontmost app")
                Button { model.hideOthers() } label: {
                    Text("Hide Others").frame(maxWidth: .infinity)
                }
            }
            if model.confirmingQuitAll {
                confirmBar
            }
        }
        .controlSize(.regular)
        .padding(12)
    }

    private var confirmBar: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(verb) \(model.quitAllTargets.count) apps?")
                .font(.callout.weight(.semibold))
            Text(model.quitAllTargets.map(\.name).joined(separator: ", "))
                .font(.caption).foregroundStyle(.secondary).lineLimit(3)
            HStack {
                Spacer()
                Button("Cancel") { model.confirmingQuitAll = false }
                Button("\(verb) All") {
                    model.confirmingQuitAll = false
                    model.quitAll(force: model.isForce)
                }
                .buttonStyle(.borderedProminent)
                .tint(model.isForce ? .red : .accentColor)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(8)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
    }

    private var footer: some View {
        HStack {
            if model.autoQuitEnabled {
                Label("Auto Quit: \(model.autoQuitMinutes) min", systemImage: "timer")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                Text("⌥ toggles Force Quit").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                openWindow(id: "settings")
                NSApp.activate(ignoringOtherApps: true)
            } label: { Image(systemName: "gearshape") }
                .buttonStyle(.borderless).help("Settings")
            Button { NSApp.terminate(nil) } label: { Image(systemName: "power") }
                .buttonStyle(.borderless).help("Quit QuitBar")
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
    }
}

struct AppRow: View {
    static let height: CGFloat = 36
    @EnvironmentObject var model: AppModel
    let app: RunningApp

    private var hovering: Bool { model.hoveredPID == app.id }
    private var selected: Bool { model.selection.contains(app.id) }
    private var excluded: Bool { model.isExcluded(app) }

    var body: some View {
        HStack(spacing: 8) {
            Toggle("", isOn: Binding(
                get: { selected },
                set: { on in
                    if on { model.selection.insert(app.id) } else { model.selection.remove(app.id) }
                }
            ))
            .labelsHidden().toggleStyle(.checkbox)

            if let icon = app.icon {
                Image(nsImage: icon).resizable().frame(width: 20, height: 20)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(app.name).lineLimit(1)
                    .foregroundStyle(excluded ? .secondary : .primary)
                subtitle
            }
            Spacer(minLength: 4)

            if hovering {
                Button { model.toggleExcluded(app) } label: {
                    Image(systemName: excluded ? "lock.fill" : "lock.open")
                }
                .buttonStyle(.borderless)
                .help(excluded ? "Excluded from Quit All / Auto Quit — click to include" : "Exclude from Quit All / Auto Quit")
                .disabled(app.bundleID == nil)

                Button { model.quit([app.id], force: model.isForce) } label: {
                    Image(systemName: model.isForce ? "xmark.octagon.fill" : "xmark.circle.fill")
                        .foregroundStyle(model.isForce ? .red : .secondary)
                }
                .buttonStyle(.borderless)
                .help(model.isForce ? "Force Quit \(app.name)" : "Quit \(app.name)")
            } else if excluded {
                Image(systemName: "lock.fill").foregroundStyle(.secondary).font(.caption)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: Self.height)
        .background(hovering ? Color.primary.opacity(0.07) : .clear)
        .contentShape(Rectangle())
        .onHover { inside in
            if inside { model.hoveredPID = app.id } else if model.hoveredPID == app.id { model.hoveredPID = nil }
        }
        .onTapGesture(count: 2) { model.activate(app) }
        .onTapGesture {
            if selected { model.selection.remove(app.id) } else { model.selection.insert(app.id) }
        }
        .contextMenu {
            Button("Show") { model.activate(app) }
            Button("Quit") { model.quit([app.id], force: false) }
            Button("Force Quit") { model.quit([app.id], force: true) }
            Divider()
            Button(excluded ? "Remove from Exclusions" : "Exclude from Quit All") { model.toggleExcluded(app) }
                .disabled(app.bundleID == nil)
        }
    }

    @ViewBuilder private var subtitle: some View {
        let parts: [String] = [
            app.isActive ? "Active" : "Idle \(Self.idle(app.lastActive))",
            app.isBackground ? "Background" : nil,
            app.isHidden ? "Hidden" : nil,
        ].compactMap { $0 }
        Text(parts.joined(separator: " · ")).font(.caption2).foregroundStyle(.secondary)
    }

    static func idle(_ date: Date) -> String {
        let s = Int(Date().timeIntervalSince(date))
        if s < 60 { return "<1m" }
        if s < 3600 { return "\(s / 60)m" }
        if s < 86400 { return "\(s / 3600)h \(s % 3600 / 60)m" }
        return "\(s / 86400)d"
    }
}
