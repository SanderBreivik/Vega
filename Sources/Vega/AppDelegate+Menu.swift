import AppKit
import ServiceManagement
import VegaCore

extension AppDelegate {
    // MARK: Menu construction
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let snap = snapshot()
        let custom = ShortcutStore().load()

        let header = NSMenuItem(title: "Open links in:", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)

        for (i, e) in snap.entries.enumerated() {
            let item = NSMenuItem(title: e.title, action: #selector(pick(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = [e.browser.bundleID, e.profile?.id ?? ""]
            item.image = e.browser.icon
            item.state = snap.isCurrent(e) ? .on : .off
            applyShortcutHint(shortcut(for: e, position: i, custom: custom), to: item)
            menu.addItem(item)
        }

        let next = NSMenuItem(title: "Switch to next", action: #selector(cycleNext), keyEquivalent: "")
        next.target = self
        applyShortcutHint(custom["next"] ?? Self.defaultNext, to: next)
        menu.addItem(next)
        if !hotKeys.failed.isEmpty {
            let warn = NSMenuItem(title: "Shortcut unavailable (used by another app): " + hotKeys.failed.joined(separator: ", "),
                                  action: nil, keyEquivalent: "")
            warn.isEnabled = false
            menu.addItem(warn)
        }

        menu.addItem(rulesItem())
        menu.addItem(.separator())

        let handlers = ["http", "https"].compactMap { defaultVega(for: $0) }
        if handlers.count == 2 {
            menu.addItem(note("✓ Vega is the default browser"))
            let current = Bundle.main.bundleURL.resolvingSymlinksInPath().path
            for path in Set(handlers.map({ $0.resolvingSymlinksInPath().path })).sorted() where path != current {
                menu.addItem(note("Links open in another copy: " + path))
            }
        } else {
            menu.addItem(action("Make Vega the default browser…", #selector(makeDefault)))
        }
        if let update = availableUpdate {
            let item = NSMenuItem(title: "Update available: Vega \(update.version)…", action: #selector(showUpdateOptions), keyEquivalent: "")
            item.target = self
            menu.addItem(item)
        }

        menu.addItem(settingsItem(entries: snap.entries, custom: custom))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Vega", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    /// Shows a shortcut next to a menu item. Only single-character keys can be displayed this way.
    private func applyShortcutHint(_ shortcut: Shortcut?, to item: NSMenuItem) {
        guard let shortcut, shortcut.label.count == 1 else { return }
        item.keyEquivalent = shortcut.label.lowercased()
        var mask: NSEvent.ModifierFlags = []
        if shortcut.modifiers & Shortcut.control != 0 { mask.insert(.control) }
        if shortcut.modifiers & Shortcut.option != 0 { mask.insert(.option) }
        if shortcut.modifiers & Shortcut.shift != 0 { mask.insert(.shift) }
        if shortcut.modifiers & Shortcut.command != 0 { mask.insert(.command) }
        item.keyEquivalentModifierMask = mask
    }

    private func submenu(_ title: String) -> (NSMenuItem, NSMenu) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let menu = NSMenu()
        menu.autoenablesItems = false
        item.submenu = menu
        return (item, menu)
    }

    private func action(_ title: String, _ selector: Selector, on: Bool? = nil, object: Any? = nil) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: selector, keyEquivalent: "")
        item.target = self
        item.representedObject = object
        if let on { item.state = on ? .on : .off }
        return item
    }

    private func note(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private func rulesItem() -> NSMenuItem {
        let (item, menu) = submenu("Rules")
        menu.addItem(action("Add Rule…", #selector(addRule)))
        menu.addItem(action("Manage Rules…", #selector(manageRules)))
        if let last = lastLink, let host = last.host {
            menu.addItem(.separator())
            menu.addItem(note("Last link: " + host))
            let source = last.sourceName ?? last.sourceBundleID ?? "Unknown"
            menu.addItem(note((last.inferred ? "Estimated source: " : "Source: ") + source))
            if let decision = last.decision { menu.addItem(note(decision)) }
        } else {
            menu.addItem(.separator())
            menu.addItem(note("No web links received since launch"))
        }
        return item
    }

    private func settingsItem(entries: [Entry], custom: [String: Shortcut]) -> NSMenuItem {
        let (item, menu) = submenu("Settings")

        // Browser list
        let (listItem, listMenu) = submenu("Edit Browser List")
        let hidden = hiddenIDs
        for b in allBrowsers() {
            let row = action(b.name, #selector(toggleHidden(_:)), on: !hidden.contains(b.bundleID), object: b.bundleID)
            row.image = b.icon
            listMenu.addItem(row)
        }
        menu.addItem(listItem)

        // Profiles
        let (profileItem, profileMenu) = submenu("Profiles")
        profileMenu.addItem(action("Add Profile…", #selector(addProfile)))
        let manual = installedBrowsers().flatMap { b in Profiles.manualProfiles(for: b.bundleID).map { (b, $0) } }
        if !manual.isEmpty { profileMenu.addItem(.separator()) }
        for (b, p) in manual {
            profileMenu.addItem(action("Remove “\(p.name)” (\(b.name))", #selector(removeProfile(_:)), object: [b.bundleID, p.id]))
        }
        if installedBrowsers().contains(where: { Profiles.accessDenied(for: $0.bundleID) }) {
            profileMenu.addItem(.separator())
            profileMenu.addItem(action("Allow automatic profile detection…", #selector(openPrivacySettings)))
        }
        menu.addItem(profileItem)

        // Shortcuts
        let (shortcutItem, shortcutMenu) = submenu("Shortcuts")
        let nextText = (custom["next"] ?? Self.defaultNext).display
        shortcutMenu.addItem(action("Switch to next: \(nextText)…", #selector(editShortcut(_:)), object: ["next", "Switch to next"]))
        shortcutMenu.addItem(.separator())
        for (i, e) in entries.enumerated() {
            let text = shortcut(for: e, position: i, custom: custom)?.display ?? "none"
            shortcutMenu.addItem(action("\(e.title): \(text)…", #selector(editShortcut(_:)), object: [e.id, e.title]))
        }
        menu.addItem(shortcutItem)

        menu.addItem(.separator())
        let strict = action("Strict Mode", #selector(toggleStrictMode), on: strictMode)
        let explanation = "Vega asks before opening a link if it can’t verify the browser or profile, or if it’s unclear which app rule applies."
        strict.setAccessibilityHelp(explanation)
        menu.addItem(strict)
        let label = NSTextField(wrappingLabelWithString: explanation)
        label.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        label.textColor = .secondaryLabelColor
        label.preferredMaxLayoutWidth = 270
        let height = ceil(label.fittingSize.height)
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 310, height: height + 6))
        label.frame = NSRect(x: 24, y: 4, width: 270, height: height)
        container.addSubview(label)
        let help = note(explanation)
        help.view = container
        menu.addItem(help)
        menu.addItem(.separator())
        menu.addItem(action("Remove tracking parameters from links", #selector(toggleTracking), on: stripTracking))
        menu.addItem(action("Launch at login", #selector(toggleLogin), on: SMAppService.mainApp.status == .enabled))

        // Updates
        let (updateItem, updateMenu) = submenu("Updates")
        updateMenu.addItem(note("Vega \(currentVersion)"))
        updateMenu.addItem(action("Check for Updates Now", #selector(checkForUpdatesNow)))
        updateMenu.addItem(action("Check Automatically", #selector(toggleAutoCheck), on: autoCheckUpdates))
        menu.addItem(updateItem)
        menu.addItem(.separator())
        menu.addItem(action("Uninstall Vega…", #selector(uninstallVega)))
        return item
    }

    // MARK: Actions
    @objc func pick(_ sender: NSMenuItem) {
        guard let parts = sender.representedObject as? [String], parts.count == 2 else { return }
        selectedBundleID = parts[0]
        if !parts[1].isEmpty { setProfile(parts[1], for: parts[0]) }
        updateStatusIcon()
    }

    @objc func toggleTracking() { stripTracking.toggle() }

    @objc func addProfile() {
        let browsers = installedBrowsers().filter { Profiles.kind(for: $0.bundleID) != nil }
        guard !browsers.isEmpty else { NSSound.beep(); return }
        let popup = NSPopUpButton(frame: NSRect(x: 0, y: 64, width: 300, height: 26))
        browsers.forEach { popup.addItem(withTitle: $0.name) }
        let name = NSTextField(frame: NSRect(x: 0, y: 32, width: 300, height: 24))
        name.placeholderString = "Name shown in the menu, e.g. Work"
        let dir = NSTextField(frame: NSRect(x: 0, y: 0, width: 300, height: 24))
        dir.placeholderString = "Chromium: Default, Profile 1…  Firefox: profile name"
        let box = NSView(frame: NSRect(x: 0, y: 0, width: 300, height: 90))
        [popup, name, dir].forEach(box.addSubview)

        let alert = NSAlert()
        alert.messageText = "Add a browser profile"
        alert.informativeText = "For Chrome, Edge, Brave etc.: open chrome://version in that profile and use the last part of “Profile Path” (e.g. Profile 1). For Firefox: the profile name from about:profiles."
        alert.accessoryView = box
        alert.addButton(withTitle: "Add")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let id = dir.stringValue.trimmingCharacters(in: .whitespaces)
        let title = name.stringValue.trimmingCharacters(in: .whitespaces)
        guard !id.isEmpty, popup.indexOfSelectedItem >= 0 else { return }
        let b = browsers[popup.indexOfSelectedItem]
        Profiles.addManualProfile(Profile(id: id, name: title.isEmpty ? id : title), for: b.bundleID)
        updateStatusIcon()
    }

    @objc func removeProfile(_ sender: NSMenuItem) {
        guard let parts = sender.representedObject as? [String], parts.count == 2 else { return }
        Profiles.removeManualProfile(id: parts[1], for: parts[0])
        updateStatusIcon()
    }

    /// Checked = shown in the list. Unchecking removes the browser; the last one can't be removed.
    @objc func toggleHidden(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        var hidden = hiddenIDs
        if hidden.contains(id) {
            hidden.remove(id)
        } else {
            guard installedBrowsers().count > 1 else { NSSound.beep(); return }
            hidden.insert(id)
        }
        hiddenIDs = hidden
        updateStatusIcon()
    }

    /// macOS blocks reading other apps' data until the user allows it (Files & Folders, per browser).
    @objc func openPrivacySettings() {
        let alert = NSAlert()
        alert.messageText = "Allow Vega to read browser profiles"
        alert.informativeText = "macOS is blocking access to your browsers' profile lists. In the window that opens, find Vega under Files & Folders and turn on the toggle for each browser. Restart Vega if the profiles don't appear."
        alert.addButton(withTitle: "Open Settings")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn,
              let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders") else { return }
        NSWorkspace.shared.open(url)
    }

    /// macOS can resolve the same bundle identifier to a different installed copy.
    func defaultVega(for scheme: String) -> URL? {
        guard let url = URL(string: "\(scheme)://example.com"),
              let app = NSWorkspace.shared.urlForApplication(toOpen: url),
              Bundle(url: app)?.bundleIdentifier == ownID else { return nil }
        return app
    }

    /// Sets https first and http only if macOS didn't already switch it too, to avoid a second prompt.
    @objc func makeDefault() {
        let appURL = Bundle.main.bundleURL
        NSWorkspace.shared.setDefaultApplication(at: appURL, toOpenURLsWithScheme: "https") { [weak self] error in
            if let error { NSLog("Could not set default for https: \(error)"); return }
            DispatchQueue.main.async {
                guard let self, self.defaultVega(for: "http") == nil else { return }
                NSWorkspace.shared.setDefaultApplication(at: appURL, toOpenURLsWithScheme: "http") { error in
                    if let error { NSLog("Could not set default for http: \(error)") }
                }
            }
        }
    }

    @objc func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch { NSLog("Login item failed: \(error)") }
    }
}
