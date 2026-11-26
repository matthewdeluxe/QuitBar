import SwiftUI

struct MenuView: View {
    @EnvironmentObject var model: AppModel

    static let width: CGFloat = 340
    private var verb: String { model.isForce ? "Force Quit" : "Quit" }

    var body: some View {
        VStack(spacing: 0) {
            header
            if model.isForce { forceBanner.transition(.move(edge: .top).combined(with: .opacity)) }
            Divider()
            appList
            Divider()
            if model.confirmingQuitAll {
                confirmBar
                Divider()
            }
            actions
        }
        .font(.system(size: 13))
        .frame(width: Self.width)
        .animation(.easeInOut(duration: 0.15), value: model.isForce)
        .animation(.easeInOut(duration: 0.15), value: model.confirmingQuitAll)
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            if model.searchText.isEmpty {
                Text("Type to filter").foregroundStyle(.tertiary)
            } else {
                Text(model.searchText)
                Button { model.searchText = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                }
                .buttonStyle(.borderless)
            }
            Spacer()
            Toggle(isOn: $model.forceMode) { Text("Force").font(.system(size: 11)) }
                .toggleStyle(.switch).controlSize(.mini)
                .help("Force quit instead of asking apps to quit. Hold ⌥ to flip temporarily.")
        }
        .padding(.horizontal, 12).frame(height: 36)
    }

    private var forceBanner: some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
            Text("Force Quit mode — apps won't be asked to save")
            Spacer()
        }
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(.white)
        .padding(.horizontal, 12).padding(.vertical, 5)
        .background(Color.red)
    }

    // MARK: List

    private var listHeight: CGFloat {
        let sections = model.sections
        let rows = sections.reduce(0) { $0 + $1.apps.count }
        let headers = sections.filter { $0.title != nil }.count
        if rows == 0 && headers == 0 { return 60 }
        return min(CGFloat(rows) * AppRow.height + CGFloat(headers) * SectionHeader.height + 10, 440)
    }

    private var appList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    let sections = model.sections
                    if sections.isEmpty {
                        Text(model.searchText.isEmpty ? "No apps running" : "No matches for “\(model.searchText)”")
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, minHeight: 50)
                    }
                    ForEach(sections) { section in
                        if let title = section.title {
                            SectionHeader(section: section, title: title)
                        }
                        ForEach(section.apps) { app in
                            AppRow(app: app)
                                .id(app.id)
                                .transition(.asymmetric(insertion: .opacity,
                                                        removal: .move(edge: .leading).combined(with: .opacity)))
                        }
                    }
                }
                .padding(.vertical, 5)
            }
            .frame(height: listHeight)
            .onChange(of: model.cursor) { _, pid in
                if let pid { withAnimation { proxy.scrollTo(pid) } }
            }
        }
    }

    // MARK: Confirm + actions

    private var confirmBar: some View {
        let targets = model.quitAllTargets
        return VStack(alignment: .leading, spacing: 8) {
            Text("\(verb) these \(targets.count) apps?").font(.system(size: 13, weight: .semibold))
            HStack(spacing: 4) {
                ForEach(targets.prefix(12)) { app in
                    if let icon = app.icon {
                        Image(nsImage: icon).resizable().interpolation(.high).frame(width: 20, height: 20).help(app.name)
                    }
                }
                if targets.count > 12 { Text("+\(targets.count - 12)").font(.caption).foregroundStyle(.secondary) }
            }
            Text("Press Return to confirm, Esc to cancel").font(.caption).foregroundStyle(.secondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.04))
    }

    private var actions: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                if model.confirmingQuitAll {
                    Button { model.confirmingQuitAll = false } label: {
                        Text("Cancel").frame(maxWidth: 80)
                    }
                    .controlSize(.large)
                }
                Button { model.primaryAction() } label: {
                    Text(model.primaryTitle).lineLimit(1).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(model.isForce ? .red : .accentColor)
                .controlSize(.large)
                .disabled(!model.primaryEnabled)

                moreMenu
            }
            Text("↑↓ select  ·  ⏎ quit  ·  ⌥ force  ·  type to filter")
                .font(.system(size: 10)).foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 8)
    }

    private var moreMenu: some View {
        Menu {
            Button("\(verb) Others") { model.quitOthers(force: model.isForce) }
            Button("Hide Others") { model.hideOthers() }
            Divider()
            Button("Select All") { model.selectAll() }
            Button("Clear Selection") { model.selection = [] }.disabled(model.selection.isEmpty)
            Divider()
            Button("Settings…") { model.openSettings(0) }
            Button("About QuitBar") { model.openSettings(3) }
            Divider()
            Button("Quit QuitBar") { NSApp.terminate(nil) }
        } label: {
            Image(systemName: "ellipsis.circle").font(.system(size: 16))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("More actions")
    }
}

struct SectionHeader: View {
    @EnvironmentObject var model: AppModel
    static let height: CGFloat = 24
    let section: AppSection
    let title: String

    var body: some View {
        HStack(spacing: 4) {
            Text(title.uppercased())
            if section.collapsible {
                Text("\(section.total)").foregroundStyle(.tertiary)
                Spacer()
                Image(systemName: "chevron.right")
                    .rotationEffect(.degrees(section.apps.isEmpty ? 0 : 90))
            } else {
                Spacer()
            }
        }
        .font(.system(size: 10, weight: .semibold))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 14)
        .frame(height: Self.height - 2, alignment: .bottom)
        .padding(.bottom, 2)
        .contentShape(Rectangle())
        .onTapGesture {
            guard section.collapsible else { return }
            withAnimation(.easeInOut(duration: 0.2)) { model.backgroundExpanded.toggle() }
        }
    }
}

struct AppRow: View {
    @EnvironmentObject var model: AppModel
    static let height: CGFloat = 28
    let app: RunningApp

    private var selected: Bool { model.selection.contains(app.id) }
    private var hovering: Bool { model.hoveredPID == app.id }
    private var excluded: Bool { model.isExcluded(app) }
    private var hasCursor: Bool { model.cursor == app.id }
    private var secondary: Color { selected ? .white.opacity(0.8) : .secondary }

    var body: some View {
        HStack(spacing: 8) {
            if let icon = app.icon {
                Image(nsImage: icon).resizable().interpolation(.high)
                    .frame(width: 20, height: 20)
                    .opacity(excluded ? 0.55 : 1)
            }
            Text(app.name)
                .lineLimit(1)
                .foregroundStyle(selected ? Color.white : (excluded ? Color.secondary : Color.primary))
            if app.isHidden {
                Circle().fill(secondary).frame(width: 5, height: 5).help("Hidden")
            }
            Spacer(minLength: 4)
            trailing
        }
        .padding(.horizontal, 8)
        .frame(height: Self.height - 2)
        .background(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(selected ? Color.accentColor : (hovering ? Color.primary.opacity(0.08) : .clear))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .strokeBorder(Color.accentColor.opacity(hasCursor && !selected ? 0.6 : 0), lineWidth: 1)
        )
        .padding(.horizontal, 6)
        .frame(height: Self.height)
        .contentShape(Rectangle())
        .onHover { inside in
            if inside { model.hoveredPID = app.id } else if model.hoveredPID == app.id { model.hoveredPID = nil }
        }
        .onTapGesture { model.click(app.id, modifiers: NSEvent.modifierFlags) }
        .contextMenu {
            Button("Switch to \(app.name)") { model.activate(app) }
            Divider()
            Button("Quit") { model.quit([app.id], force: false) }
            Button("Force Quit") { model.quit([app.id], force: true) }
            Divider()
            Button(excluded ? "Remove from Exclusions" : "Exclude from Quit All") { model.toggleExcluded(app) }
                .disabled(app.bundleID == nil)
        }
    }

    @ViewBuilder private var trailing: some View {
        let status = model.quitStatus(app.id)
        if status.stuck {
            Text("Not responding").font(.system(size: 11)).foregroundStyle(selected ? .white : .orange)
            Button("Force Quit") { model.quit([app.id], force: true) }
                .controlSize(.mini).tint(.red).buttonStyle(.borderedProminent)
        } else if status.pending {
            ProgressView().controlSize(.small).scaleEffect(0.7).frame(width: 16, height: 16)
        } else if hovering {
            Text(detail).font(.system(size: 11)).foregroundStyle(secondary).lineLimit(1)
            Button { model.toggleExcluded(app) } label: {
                Image(systemName: excluded ? "lock.fill" : "lock.open")
            }
            .buttonStyle(.borderless)
            .foregroundStyle(secondary)
            .help(excluded ? "Excluded from Quit All and Auto Quit. Click to include." : "Exclude from Quit All and Auto Quit")
            .disabled(app.bundleID == nil)

            Button { model.quit([app.id], force: model.isForce) } label: {
                Image(systemName: model.isForce ? "xmark.octagon.fill" : "xmark.circle.fill")
            }
            .buttonStyle(.borderless)
            .foregroundStyle(model.isForce ? (selected ? .white : .red) : secondary)
            .help("\(model.isForce ? "Force Quit" : "Quit") \(app.name)")
        } else if excluded {
            Image(systemName: "lock.fill").font(.system(size: 10)).foregroundStyle(secondary)
        } else if model.autoQuitEnabled && !app.isCurrent && !app.isBackground {
            Text(AppModel.idleString(since: app.lastActive, now: model.tick))
                .font(.system(size: 11).monospacedDigit()).foregroundStyle(secondary)
                .help("Time since last used")
        }
    }

    private var detail: String {
        var parts: [String] = []
        if app.isHidden { parts.append("Hidden") }
        if !app.isCurrent && !app.isBackground {
            parts.append("idle \(AppModel.idleString(since: app.lastActive, now: model.tick))")
        }
        return parts.joined(separator: " · ")
    }
}
