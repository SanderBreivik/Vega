import AppKit
import ServiceManagement
import VegaCore

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    var statusItem: NSStatusItem!
    let ownID = Bundle.main.bundleIdentifier ?? "app.vega.Vega"
    let hotKeys = HotKeyManager()
    var lastLink: LastLink?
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
        if selectedBundleID == nil { selectedBundleID = installedBrowsers().first?.bundleID }
        rebuildHotKeys()
        checkForUpdatesIfDue()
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
        var source: NSRunningApplication?
        if let pid = event.attributeDescriptor(forKeyword: AEKeyword(keySenderPIDAttr))?.int32Value, pid > 0 {
            source = NSRunningApplication(processIdentifier: pid)
        }
        route([url], from: source)
    }

    /// Files (e.g. .html documents) still arrive here.
    func application(_ application: NSApplication, open urls: [URL]) {
        route(urls, from: nil)
    }

    /// Cleans the links, picks the browser (a matching rule wins over the selected one) and opens them.
    func route(_ urls: [URL], from source: NSRunningApplication?) {
        let links = stripTracking ? urls.map(LinkCleaner.clean) : urls
        let sourceID = source?.bundleIdentifier
        let host = links.first?.host
        lastLink = LastLink(host: host, sourceBundleID: sourceID, sourceName: source?.localizedName)

        if let rule = RuleStore().load().bestMatch(sourceBundleID: sourceID, host: host),
           let browser = allBrowsers().first(where: { $0.bundleID == rule.targetBundleID }) {
            let profile = rule.targetProfileID.map { Profile(id: $0, name: rule.targetProfileName ?? $0) }
            open(links, in: browser, profile: profile)
            return
        }

        // Only the chosen browser's profiles are needed here, so skip the full snapshot.
        let browsers = installedBrowsers()
        guard let browser = browsers.first(where: { $0.bundleID == selectedBundleID }) ?? browsers.first else { return }
        open(links, in: browser, profile: selectedProfile(for: browser, among: Profiles.profiles(for: browser.bundleID)))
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
