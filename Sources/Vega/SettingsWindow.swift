import AppKit
import ServiceManagement
import SwiftUI
import VegaCore

extension AppDelegate {
    func offerLaunchAtLogin(firstLaunch: Bool, directLaunch: Bool) {
        let service = SMAppService.mainApp
        guard LoginPrompt().shouldAsk(firstLaunch: firstLaunch, directLaunch: directLaunch && lastLink == nil,
                                      unregistered: service.status == .notRegistered) else { return }
        let alert = NSAlert()
        alert.messageText = "Launch Vega when you log in?"
        alert.informativeText = "Keep Vega in the menu bar and have your browser shortcuts ready when you sign in. You can change this anytime in Settings → General."
        alert.addButton(withTitle: "Launch at Login")
        alert.addButton(withTitle: "No Thanks").keyEquivalent = "\u{1b}"
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        setLaunchAtLogin(true)
        if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        LoginPrompt().dismiss()
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    @objc func showSettings() {
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow.makeKeyAndOrderFront(nil)
    }
}

final class SettingsWindow: NSWindow {
    init(app: AppDelegate) {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 550, height: 460),
                   styleMask: [.titled, .closable, .miniaturizable, .resizable],
                   backing: .buffered, defer: false)
        title = "Vega Settings"
        isReleasedWhenClosed = false
        contentMinSize = NSSize(width: 500, height: 360)
        contentView = NSHostingView(rootView: SettingsView(model: SettingsModel(app: app)))
        center()
        setFrameAutosaveName("VegaSettings")
    }

    // A menu bar accessory has no standard File → Close menu item.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
           event.charactersIgnoringModifiers == "w" {
            performClose(nil)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

private enum SettingsPane: String, CaseIterable {
    case general = "General", browsers = "Browsers", shortcuts = "Shortcuts", updates = "Updates"

    var symbol: String {
        switch self {
        case .general: return "gearshape"
        case .browsers: return "macwindow"
        case .shortcuts: return "keyboard"
        case .updates: return "arrow.triangle.2.circlepath"
        }
    }
}

@MainActor
private final class SettingsModel: ObservableObject {
    unowned let app: AppDelegate
    @Published var pane = SettingsPane.general
    @Published var browsers: [Browser] = []
    @Published var entries: [Entry] = []
    @Published var custom: [String: Shortcut] = [:]
    @Published var needsAccess = false
    @Published var login = SMAppService.mainApp.status

    init(app: AppDelegate) { self.app = app }

    func refresh() {
        switch pane {
        case .general:
            login = SMAppService.mainApp.status
        case .browsers:
            browsers = app.allBrowsers()
            let hidden = app.hiddenIDs
            needsAccess = browsers.contains { !hidden.contains($0.bundleID) && Profiles.accessDenied(for: $0.bundleID) }
        case .shortcuts:
            entries = app.snapshot().entries
            custom = ShortcutStore().load()
        case .updates:
            break
        }
    }

    func setting(_ key: ReferenceWritableKeyPath<AppDelegate, Bool>) -> Binding<Bool> {
        Binding(get: { self.app[keyPath: key] }, set: { value in
            self.objectWillChange.send()
            self.app[keyPath: key] = value
        })
    }

    func visibility(_ id: String) -> Binding<Bool> {
        Binding(get: { !self.app.hiddenIDs.contains(id) }, set: { visible in
            var hidden = self.app.hiddenIDs
            if visible {
                hidden.remove(id)
            } else {
                guard self.browsers.contains(where: { $0.bundleID != id && !hidden.contains($0.bundleID) }) else { return }
                hidden.insert(id)
            }
            self.app.hiddenIDs = hidden
            self.app.updateStatusIcon()
            self.refresh()
        })
    }

    func setLogin(_ enabled: Bool) {
        app.setLaunchAtLogin(enabled)
        login = SMAppService.mainApp.status
    }
}

private struct SettingsView: View {
    @ObservedObject var model: SettingsModel
    private var app: AppDelegate { model.app }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                ForEach(SettingsPane.allCases, id: \.self) { pane in
                    let selected = model.pane == pane
                    Button {
                        model.pane = pane
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: pane.symbol).font(.system(size: 19)).frame(height: 22)
                            Text(pane.rawValue).font(.callout)
                        }
                        .frame(width: 90, height: 52)
                        .foregroundStyle(selected ? Color.accentColor : Color.primary)
                        .background(selected ? Color.accentColor.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 8))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .padding(.vertical, 8)
            Divider()
            Form {
                switch model.pane {
                case .general: general
                case .browsers: browsers
                case .shortcuts: shortcuts
                case .updates: updates
                }
            }
            .formStyle(.grouped)
            .toggleStyle(.switch)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .onChange(of: model.pane) { _ in model.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { note in
            if note.object is SettingsWindow { model.refresh() }
        }
    }

    @ViewBuilder private var general: some View {
        Section("Links") {
            Toggle(isOn: model.setting(\.strictMode)) {
                Text("Strict Mode")
                Text("Ask before opening a link if Vega can’t verify the browser or profile, or if it’s unclear which app rule applies.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Toggle("Remove tracking parameters from links", isOn: model.setting(\.stripTracking))
            Button("Manage Rules…") { app.manageRules() }
        }
        Section("Startup") {
            Toggle("Launch at login", isOn: Binding(
                get: { model.login == .enabled || model.login == .requiresApproval },
                set: model.setLogin))
            if model.login == .requiresApproval {
                Button("Approve in Login Items…") { SMAppService.openSystemSettingsLoginItems() }
            }
        }
        Section {
            Button("Uninstall Vega…", role: .destructive) { app.uninstallVega() }
        }
    }

    @ViewBuilder private var browsers: some View {
        let hidden = app.hiddenIDs
        let visible = model.browsers.filter { !hidden.contains($0.bundleID) }
        Section("Show in the menu bar") {
            ForEach(model.browsers, id: \.bundleID) { browser in
                Toggle(isOn: model.visibility(browser.bundleID)) {
                    Label { Text(browser.name) } icon: { Image(nsImage: browser.icon) }
                }
                .disabled(visible.count == 1 && visible.first?.bundleID == browser.bundleID)
            }
        }
        Section("Manual profiles") {
            ForEach(visible, id: \.bundleID) { browser in
                ForEach(Profiles.manualProfiles(for: browser.bundleID), id: \.id) { profile in
                    LabeledContent("\(browser.name) — \(profile.name)") {
                        Button("Remove") {
                            Profiles.removeManualProfile(id: profile.id, for: browser.bundleID)
                            app.updateStatusIcon()
                            model.refresh()
                        }
                    }
                }
            }
            Button("Add Profile…") {
                app.addProfile()
                model.refresh()
            }
            .disabled(!visible.contains { Profiles.kind(for: $0.bundleID) != nil })
            if model.needsAccess {
                Button("Allow automatic profile detection…") { app.openPrivacySettings() }
            }
        }
    }

    @ViewBuilder private var shortcuts: some View {
        Section("Global shortcuts") {
            shortcutRow("next", "Switch to next", model.custom["next"] ?? AppDelegate.defaultNext)
            ForEach(Array(model.entries.enumerated()), id: \.element.id) { index, entry in
                shortcutRow(entry.id, entry.title, app.shortcut(for: entry, position: index, custom: model.custom))
            }
        }
        if !app.hotKeys.failed.isEmpty {
            Text("Unavailable shortcuts: " + app.hotKeys.failed.joined(separator: ", "))
                .foregroundStyle(.secondary)
        }
    }

    private func shortcutRow(_ id: String, _ name: String, _ shortcut: Shortcut?) -> some View {
        LabeledContent(name) {
            Button(shortcut?.display ?? "Set Shortcut…") {
                app.recordShortcut(id: id, name: name)
                model.refresh()
            }
            .accessibilityLabel("Edit shortcut for \(name)")
        }
    }

    private var updates: some View {
        Section("Vega \(app.currentVersion)") {
            Toggle("Check automatically", isOn: model.setting(\.autoCheckUpdates))
            Text("Vega checks GitHub at launch, at most once a day. The check never includes your links.")
                .font(.callout).foregroundStyle(.secondary)
            Button("Check for Updates Now") { app.checkForUpdatesNow() }
        }
    }
}
