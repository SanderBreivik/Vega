import AppKit
import VegaCore

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    var statusItem: NSStatusItem!
    lazy var settingsWindow = SettingsWindow(app: self)
    let ownID = Bundle.main.bundleIdentifier ?? "app.vega.Vega"
    let hotKeys = HotKeyManager()
    var lastLink: LastLink?
    private var previousApp: (app: NSRunningApplication, time: TimeInterval)?
    var availableUpdate: ReleaseInfo?
    private var titleReset: DispatchWorkItem?

    // MARK: Settings
    private let selectedKey = "selectedBrowserBundleID"
    private let profileKey = "selectedProfiles"
    private let hiddenKey = "hiddenBrowserBundleIDs"

    var selectedBundleID: String? {
        get { UserDefaults.standard.string(forKey: selectedKey) }
        set { UserDefaults.standard.set(newValue, forKey: selectedKey) }
    }

    var hiddenIDs: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: hiddenKey) ?? []) }
        set { UserDefaults.standard.set(Array(newValue), forKey: hiddenKey) }
    }

    /// Remove utm_*, fbclid etc. from links. On unless the user turns it off.
    var stripTracking: Bool {
        get { UserDefaults.standard.object(forKey: "stripTracking") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "stripTracking") }
    }

    // MARK: Profiles (remembered per browser)
    /// The remembered profile for a browser, or nil when it has only one profile.
    func selectedProfile(for b: Browser, among profiles: [Profile]) -> Profile? {
        guard profiles.count > 1 else { return nil }
        let saved = (UserDefaults.standard.dictionary(forKey: profileKey) as? [String: String])?[b.bundleID]
        return profiles.first { $0.id == saved } ?? profiles.first
    }

    func setProfile(_ id: String, for bundleID: String) {
        var d = (UserDefaults.standard.dictionary(forKey: profileKey) as? [String: String]) ?? [:]
        d[bundleID] = id
        UserDefaults.standard.set(d, forKey: profileKey)
    }

    // MARK: Browser discovery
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
    func applicationWillFinishLaunching(_ notification: Notification) {
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(appDeactivated(_:)),
            name: NSWorkspace.didDeactivateApplicationNotification, object: nil)
        // Web links arrive as "get URL" Apple events, which (unlike application(_:open:)) tell us the sending app.
        NSAppleEventManager.shared().setEventHandler(
            self, andSelector: #selector(handleGetURL(_:replyEvent:)),
            forEventClass: AEEventClass(kInternetEventClass), andEventID: AEEventID(kAEGetURL))
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.autoenablesItems = false // submenu parents have no action and would be greyed out
        menu.delegate = self
        statusItem.menu = menu
        updateStatusIcon()
        let firstLaunch = selectedBundleID == nil
        if firstLaunch { selectedBundleID = installedBrowsers().first?.bundleID }
        rebuildHotKeys()
        checkForUpdatesIfDue()
        let directLaunch = notification.userInfo?[NSApplication.launchIsDefaultUserInfoKey] as? Bool == true
        DispatchQueue.main.async { [weak self] in
            self?.offerLaunchAtLogin(firstLaunch: firstLaunch, directLaunch: directLaunch)
        }
    }

    // MARK: Selecting
    func select(_ e: Entry) {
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

    func updateStatusIcon() {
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

    // MARK: Opening links
    @objc func handleGetURL(_ event: NSAppleEventDescriptor, replyEvent: NSAppleEventDescriptor) {
        guard let string = event.paramDescriptor(forKeyword: AEKeyword(keyDirectObject))?.stringValue,
              let url = URL(string: string) else { return }
        route([url], event: event)
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        route(urls, event: NSAppleEventManager.shared().currentAppleEvent)
    }

    @objc private func appDeactivated(_ note: Notification) {
        guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              app.activationPolicy == .regular, app.bundleIdentifier != ownID else { return }
        previousApp = (app, ProcessInfo.processInfo.systemUptime)
    }

    /// Launch Services can deliver the event on behalf of another process.
    private func linkSource(_ event: NSAppleEventDescriptor?) -> (app: NSRunningApplication?, inferred: Bool) {
        // A kpid descriptor stores native PID bytes. int32Value returns zero for this type.
        let addressPIDs = [keyOriginalAddressAttr, keyAddressAttr].compactMap { key -> pid_t? in
            guard let data = event?.attributeDescriptor(forKeyword: AEKeyword(key))?
                .coerce(toDescriptorType: DescType(typeKernelProcessID))?.data,
                  data.count == MemoryLayout<pid_t>.size else { return nil }
            return data.withUnsafeBytes { $0.loadUnaligned(as: pid_t.self) }
        }
        let sender = event?.attributeDescriptor(forKeyword: AEKeyword(keySenderPIDAttr))?.int32Value
        for pid in addressPIDs + [sender ?? 0] {
            guard pid > 0,
                  let app = NSRunningApplication(processIdentifier: pid),
                  let id = app.bundleIdentifier, id != ownID,
                  !LinkSource.isRelay(id) else { continue }
            return (app, false)
        }
        // A shared WebKit or Launch Services process is not the app the user clicked in.
        if let active = NSWorkspace.shared.frontmostApplication,
           let id = active.bundleIdentifier, id != ownID, !LinkSource.isRelay(id) {
            return (active, true)
        }
        // During activation Vega can already be frontmost before the URL arrives.
        if let previousApp, !previousApp.app.isTerminated,
           ProcessInfo.processInfo.systemUptime - previousApp.time < 1 {
            return (previousApp.app, true)
        }
        return (nil, false)
    }

    var strictMode: Bool {
        get { UserDefaults.standard.bool(forKey: "strictMode") }
        set { UserDefaults.standard.set(newValue, forKey: "strictMode") }
    }

    private func route(_ urls: [URL], event: NSAppleEventDescriptor?) {
        let links = urls.filter(WebLink.isValid)
        guard !links.isEmpty else { return }
        let source = linkSource(event)
        let rules = RuleStore().load()
        let browsers = allBrowsers()
        let visible = browsers.filter { !hiddenIDs.contains($0.bundleID) }
        let selected = visible.first { $0.bundleID == selectedBundleID }
        for url in links {
            let link = stripTracking ? LinkCleaner.clean(url) : url
            let sourceID = link.host == nil ? nil : source.app?.bundleIdentifier
            let decision = LinkDecision(url: link, rules: rules, sourceID: sourceID, inferred: source.inferred)
            lastLink = LastLink(host: link.host, sourceBundleID: sourceID,
                                sourceName: source.app?.localizedName, inferred: source.inferred)
            var warnings: [String] = []
            if strictMode && decision.uncertainSource {
                warnings.append("Vega could not verify the sending app.")
            }
            let browser: Browser
            var profile: Profile?
            let reason: String
            if let rule = decision.rule, let target = browsers.first(where: { $0.bundleID == rule.targetBundleID }) {
                browser = target
                profile = rule.targetProfileID.map { Profile(id: $0, name: rule.targetProfileName ?? $0) }
                reason = "Matched rule: " + rule.title
            } else {
                guard let fallback = selected ?? visible.first else {
                    lastLink?.decision = "No browser available"
                    if strictMode { showMissingBrowser() }
                    continue
                }
                browser = fallback
                if let rule = decision.rule {
                    warnings.append("The rule’s browser (\(rule.targetName)) is unavailable.")
                } else if selected == nil {
                    warnings.append("The selected browser is unavailable.")
                }
                let profiles = Profiles.profiles(for: browser.bundleID)
                profile = selectedProfile(for: browser, among: profiles)
                if strictMode, let saved = UserDefaults.standard.dictionary(forKey: profileKey)?[browser.bundleID] as? String {
                    if let requested = profiles.first(where: { $0.id == saved }) {
                        profile = requested
                    } else {
                        warnings.append("The selected profile is unavailable.")
                    }
                }
                reason = decision.rule == nil ? "No matching rule" : "Rule browser unavailable"
            }
            if strictMode, let requested = profile, !Profiles.isAvailable(requested.id, for: browser.bundleID) {
                warnings.append("Vega could not verify the profile “\(requested.name)”.")
                profile = nil
            }
            var destination = Entry(browser: browser, profile: profile)
            if strictMode && !warnings.isEmpty {
                guard let choice = chooseOnce(for: link, suggested: destination, warnings: warnings) else {
                    lastLink?.decision = "Cancelled"
                    continue
                }
                destination = choice
                lastLink?.decision = "Confirmed → " + choice.title
            } else {
                lastLink?.decision = decision.rule != nil && warnings.isEmpty ? reason : reason + " → " + destination.title
            }
            open([decision.url], in: destination.browser, profile: destination.profile)
        }
    }

    private func chooseOnce(for link: URL, suggested: Entry, warnings: [String]) -> Entry? {
        // Keep the suggested target even when a rule points to a hidden browser.
        let choices = [suggested] + snapshot().entries.filter { $0.id != suggested.id }
        let picker = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 340, height: 26))
        picker.setAccessibilityLabel("Open this link in")
        for (index, entry) in choices.enumerated() {
            let title = entry.profile == nil && Profiles.kind(for: entry.browser.bundleID) != nil
                ? entry.browser.name + " — Browser default" : entry.title
            let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            item.image = entry.browser.icon
            item.tag = index
            picker.menu?.addItem(item)
        }
        picker.selectItem(at: 0)

        let alert = NSAlert()
        alert.messageText = "Where should Vega open \(link.host ?? "this link")?"
        alert.informativeText = (warnings + ["Your choice applies only to this link."]).joined(separator: "\n")
        alert.accessoryView = picker
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Open Once")
        NSApp.activate(ignoringOtherApps: true)
        while alert.runModal() == .alertSecondButtonReturn {
            guard let index = picker.selectedItem?.tag, choices.indices.contains(index) else { return nil }
            let choice = choices[index]
            if let profile = choice.profile, !Profiles.isAvailable(profile.id, for: choice.browser.bundleID) {
                alert.informativeText = "Vega can’t verify “\(choice.title)”. Choose another destination or cancel."
                continue
            }
            return choice
        }
        return nil
    }

    private func showMissingBrowser() {
        let alert = NSAlert()
        alert.messageText = "No browser available"
        alert.informativeText = "Check Settings → Browsers. The link was not opened."
        alert.runModal()
    }

    func open(_ urls: [URL], in browser: Browser, profile: Profile?) {
        let config = NSWorkspace.OpenConfiguration()
        if let profile, let args = Profiles.arguments(for: browser.bundleID, profile: profile, urls: urls) {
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
}
