import AppKit
import ServiceManagement
import Carbon.HIToolbox
import VegaCore

struct Browser {
    let name: String
    let url: URL
    let bundleID: String
    /// A private copy, so resizing never touches the shared image NSWorkspace may cache.
    var icon: NSImage { sizedIcon(16) }

    func sizedIcon(_ side: CGFloat) -> NSImage {
        let shared = NSWorkspace.shared.icon(forFile: url.path)
        let img = (shared.copy() as? NSImage) ?? shared
        img.size = NSSize(width: side, height: side)
        return img
    }
}

/// One row in the list: a browser, or one profile of a browser that has several profiles.
struct Entry {
    let browser: Browser
    let profile: Profile?
    var title: String { profile.map { "\(browser.name) — \($0.name)" } ?? browser.name }
}

/// Browser/profile state gathered once per menu open, hotkey press or link click, so the disk
/// and app-list lookups aren't repeated for every menu row.
struct Snapshot {
    let entries: [Entry]
    let current: Browser?
    let currentProfile: Profile?

    func isCurrent(_ e: Entry) -> Bool {
        guard let current, current.bundleID == e.browser.bundleID else { return false }
        return e.profile?.id == currentProfile?.id
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private let selectedKey = "selectedBrowserBundleID"
    private let ownID = Bundle.main.bundleIdentifier ?? "app.vega.Vega"

    private var selectedBundleID: String? {
        get { UserDefaults.standard.string(forKey: selectedKey) }
        set { UserDefaults.standard.set(newValue, forKey: selectedKey) }
    }

    // MARK: Profiles (remembered per browser)
    private let profileKey = "selectedProfiles"
    /// The remembered profile for a browser, or nil when it has only one profile.
    private func selectedProfile(for b: Browser, among profiles: [Profile]) -> Profile? {
        guard profiles.count > 1 else { return nil }
        let saved = (UserDefaults.standard.dictionary(forKey: profileKey) as? [String: String])?[b.bundleID]
        return profiles.first { $0.id == saved } ?? profiles.first
    }
    private func setProfile(_ id: String, for bundleID: String) {
        var d = (UserDefaults.standard.dictionary(forKey: profileKey) as? [String: String]) ?? [:]
        d[bundleID] = id
        UserDefaults.standard.set(d, forKey: profileKey)
    }

    // MARK: Browser discovery
    private let hiddenKey = "hiddenBrowserBundleIDs"
    private var hiddenIDs: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: hiddenKey) ?? []) }
        set { UserDefaults.standard.set(Array(newValue), forKey: hiddenKey) }
    }

    /// Browsers shown in the menu (excludes ones the user removed).
    func installedBrowsers() -> [Browser] {
        let hidden = hiddenIDs
        return allBrowsers().filter { !hidden.contains($0.bundleID) }
    }

    /// Every browser found on the system, including hidden ones.
    func allBrowsers() -> [Browser] {
        guard let probe = URL(string: "https://example.com") else { return [] }
        var seen = Set<String>()
        var result: [Browser] = []
        for appURL in NSWorkspace.shared.urlsForApplications(toOpen: probe) {
            guard let bundle = Bundle(url: appURL), let id = bundle.bundleIdentifier,
                  id != ownID, seen.insert(id).inserted else { continue }
            let name = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
                ?? appURL.deletingPathExtension().lastPathComponent
            result.append(Browser(name: name, url: appURL, bundleID: id))
        }
        return result.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Browsers with several profiles contribute one entry per profile; others a single entry.
    func snapshot() -> Snapshot {
        let browsers = installedBrowsers()
        let selected = browsers.first { $0.bundleID == selectedBundleID } ?? browsers.first
        var entries: [Entry] = []
        var currentProfile: Profile?
        for b in browsers {
            let profiles = Profiles.profiles(for: b.bundleID)
            if profiles.count > 1 {
                entries += profiles.map { Entry(browser: b, profile: $0) }
            } else {
                entries.append(Entry(browser: b, profile: nil))
            }
            if b.bundleID == selected?.bundleID { currentProfile = selectedProfile(for: b, among: profiles) }
        }
        return Snapshot(entries: entries, current: selected, currentProfile: currentProfile)
    }

    // MARK: Lifecycle
    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.autoenablesItems = false // submenu parents have no action and would be greyed out
        menu.delegate = self
        statusItem.menu = menu
        updateStatusIcon()
        if selectedBundleID == nil { selectedBundleID = installedBrowsers().first?.bundleID }
        registerHotKeys()
    }

    // MARK: Global shortcuts (⌃⌥1–9 = entry no. N, ⌃⌥B = next entry)
    private var hotKeyRefs: [EventHotKeyRef?] = []
    private var failedHotKeys: [String] = []
    private let numberKeyCodes: [UInt32] = [18, 19, 20, 21, 23, 22, 26, 28, 25] // 1...9

    private func registerHotKeys() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
            guard let userData else { return OSStatus(eventNotHandledErr) }
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
            let me = Unmanaged<AppDelegate>.fromOpaque(userData).takeUnretainedValue()
            DispatchQueue.main.async { me.handleHotKey(Int(hk.id)) }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
        guard status == noErr else {
            NSLog("Could not install hotkey handler: \(status)")
            failedHotKeys = ["all shortcuts"]
            return
        }

        let mods = UInt32(controlKey | optionKey)
        func reg(_ code: UInt32, _ id: UInt32, _ label: String) {
            var ref: EventHotKeyRef?
            let result = RegisterEventHotKey(code, mods, EventHotKeyID(signature: OSType(0x56454741), id: id),
                                             GetApplicationEventTarget(), 0, &ref)
            if result == noErr { hotKeyRefs.append(ref) }
            else {
                NSLog("Could not register ⌃⌥\(label): \(result)")
                failedHotKeys.append("⌃⌥\(label)")
            }
        }
        for (i, code) in numberKeyCodes.enumerated() { reg(code, UInt32(i + 1), String(i + 1)) }
        reg(11, 100, "B") // B = switch to next
    }

    private func handleHotKey(_ id: Int) {
        let snap = snapshot()
        let all = snap.entries
        guard !all.isEmpty else { return }
        if id == 100 {
            let idx = all.firstIndex(where: snap.isCurrent) ?? -1
            select(all[(idx + 1) % all.count])
        } else if id >= 1, id <= all.count {
            select(all[id - 1])
        }
    }

    private var titleReset: DispatchWorkItem?

    private func select(_ e: Entry) {
        selectedBundleID = e.browser.bundleID
        if let p = e.profile { setProfile(p.id, for: e.browser.bundleID) }
        updateStatusIcon()
        statusItem.button?.title = " " + e.title
        // Cancel any earlier reset so a quick second switch keeps its title for the full time.
        titleReset?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.statusItem.button?.title = "" }
        titleReset = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: work)
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        // Only the chosen browser's profiles are needed here, so skip the full snapshot.
        let browsers = installedBrowsers()
        guard let browser = browsers.first(where: { $0.bundleID == selectedBundleID }) ?? browsers.first else { return }
        let config = NSWorkspace.OpenConfiguration()
        if let profile = selectedProfile(for: browser, among: Profiles.profiles(for: browser.bundleID)),
           let args = Profiles.arguments(for: browser.bundleID, profile: profile, urls: urls) {
            // Launch with profile arguments; a running instance receives the URLs and handles them.
            config.arguments = args
            config.createsNewApplicationInstance = true
            NSWorkspace.shared.openApplication(at: browser.url, configuration: config) { _, error in
                if let error { NSLog("Could not open with profile: \(error)") }
            }
        } else {
            NSWorkspace.shared.open(urls, withApplicationAt: browser.url, configuration: config)
        }
    }

    // MARK: Status item
    private func updateStatusIcon() {
        guard let button = statusItem.button else { return }
        let snap = snapshot()
        if let b = snap.current {
            button.image = b.sizedIcon(18)
            let profile = snap.currentProfile.map { " (\($0.name))" } ?? ""
            button.toolTip = "Default browser: \(b.name)\(profile)"
        } else {
            button.image = NSImage(systemSymbolName: "globe", accessibilityDescription: "Browser")
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let header = NSMenuItem(title: "Open links in:", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)

        let snap = snapshot()
        for (i, e) in snap.entries.enumerated() {
            let item = NSMenuItem(title: e.title, action: #selector(pick(_:)),
                                  keyEquivalent: i < 9 ? String(i + 1) : "")
            item.keyEquivalentModifierMask = [.control, .option]
            item.target = self
            item.representedObject = [e.browser.bundleID, e.profile?.id ?? ""]
            item.image = e.browser.icon
            item.state = snap.isCurrent(e) ? .on : .off
            menu.addItem(item)
        }

        let next = NSMenuItem(title: "Switch to next", action: #selector(cycleNext), keyEquivalent: "b")
        next.keyEquivalentModifierMask = [.control, .option]
        next.target = self
        menu.addItem(next)
        if !failedHotKeys.isEmpty {
            let warn = NSMenuItem(title: "Shortcut unavailable (used by another app): " + failedHotKeys.joined(separator: ", "),
                                  action: nil, keyEquivalent: "")
            warn.isEnabled = false
            menu.addItem(warn)
        }

        let editItem = NSMenuItem(title: "Edit Browser List", action: nil, keyEquivalent: "")
        let editMenu = NSMenu()
        editMenu.autoenablesItems = false
        let hidden = hiddenIDs
        for b in allBrowsers() {
            let item = NSMenuItem(title: b.name, action: #selector(toggleHidden(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = b.bundleID
            item.image = b.icon
            item.state = hidden.contains(b.bundleID) ? .off : .on
            editMenu.addItem(item)
        }
        editItem.submenu = editMenu
        menu.addItem(editItem)

        let profileItem = NSMenuItem(title: "Profiles", action: nil, keyEquivalent: "")
        let profileMenu = NSMenu()
        profileMenu.autoenablesItems = false
        let add = NSMenuItem(title: "Add Profile…", action: #selector(addProfile), keyEquivalent: "")
        add.target = self
        profileMenu.addItem(add)
        let manual = installedBrowsers().flatMap { b in Profiles.manualProfiles(for: b.bundleID).map { (b, $0) } }
        if !manual.isEmpty {
            profileMenu.addItem(.separator())
            for (b, p) in manual {
                let r = NSMenuItem(title: "Remove “\(p.name)” (\(b.name))", action: #selector(removeProfile(_:)), keyEquivalent: "")
                r.target = self
                r.representedObject = [b.bundleID, p.id]
                profileMenu.addItem(r)
            }
        }
        if installedBrowsers().contains(where: { Profiles.accessDenied(for: $0.bundleID) }) {
            profileMenu.addItem(.separator())
            let grant = NSMenuItem(title: "Allow automatic profile detection…", action: #selector(openPrivacySettings), keyEquivalent: "")
            grant.target = self
            profileMenu.addItem(grant)
        }
        profileItem.submenu = profileMenu
        menu.addItem(profileItem)

        menu.addItem(.separator())
        if !isDefaultBrowser {
            let setDefault = NSMenuItem(title: "Make Vega the default browser…",
                                        action: #selector(makeDefault), keyEquivalent: "")
            setDefault.target = self
            menu.addItem(setDefault)
        } else {
            let ok = NSMenuItem(title: "✓ Vega is the default browser", action: nil, keyEquivalent: "")
            ok.isEnabled = false
            menu.addItem(ok)
        }

        let login = NSMenuItem(title: "Launch at login", action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)

        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Vega", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    // MARK: Actions
    @objc private func pick(_ sender: NSMenuItem) {
        guard let parts = sender.representedObject as? [String], parts.count == 2 else { return }
        selectedBundleID = parts[0]
        if !parts[1].isEmpty { setProfile(parts[1], for: parts[0]) }
        updateStatusIcon()
    }

    @objc private func addProfile() {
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

    @objc private func removeProfile(_ sender: NSMenuItem) {
        guard let parts = sender.representedObject as? [String], parts.count == 2 else { return }
        Profiles.removeManualProfile(id: parts[1], for: parts[0])
        updateStatusIcon()
    }

    /// Checked = shown in the list. Unchecking removes the browser; the last one can't be removed.
    @objc private func toggleHidden(_ sender: NSMenuItem) {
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
    @objc private func openPrivacySettings() {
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

    @objc private func cycleNext() { handleHotKey(100) }

    /// True only if Vega handles both http and https.
    private var isDefaultBrowser: Bool {
        ["http", "https"].allSatisfy { scheme in
            guard let url = URL(string: "\(scheme)://example.com"),
                  let app = NSWorkspace.shared.urlForApplication(toOpen: url) else { return false }
            return Bundle(url: app)?.bundleIdentifier == ownID
        }
    }

    /// Sets https first and http only if macOS didn't already switch it too, to avoid a second prompt.
    @objc private func makeDefault() {
        let appURL = Bundle.main.bundleURL
        NSWorkspace.shared.setDefaultApplication(at: appURL, toOpenURLsWithScheme: "https") { [weak self] error in
            if let error { NSLog("Could not set default for https: \(error)"); return }
            DispatchQueue.main.async {
                guard let self, let http = URL(string: "http://example.com"),
                      NSWorkspace.shared.urlForApplication(toOpen: http).flatMap({ Bundle(url: $0)?.bundleIdentifier }) != self.ownID
                else { return }
                NSWorkspace.shared.setDefaultApplication(at: appURL, toOpenURLsWithScheme: "http") { error in
                    if let error { NSLog("Could not set default for http: \(error)") }
                }
            }
        }
    }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch { NSLog("Login item failed: \(error)") }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
