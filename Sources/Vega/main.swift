import AppKit
import ServiceManagement
import Carbon.HIToolbox

struct Browser {
    let name: String
    let url: URL
    let bundleID: String
    var icon: NSImage {
        let img = NSWorkspace.shared.icon(forFile: url.path)
        img.size = NSSize(width: 16, height: 16)
        return img
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private let selectedKey = "selectedBrowserBundleID"
    private let ownID = Bundle.main.bundleIdentifier ?? ""

    private var selectedBundleID: String? {
        get { UserDefaults.standard.string(forKey: selectedKey) }
        set { UserDefaults.standard.set(newValue, forKey: selectedKey) }
    }

    // MARK: Browser discovery
    func installedBrowsers() -> [Browser] {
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

    var selectedBrowser: Browser? {
        let all = installedBrowsers()
        return all.first { $0.bundleID == selectedBundleID } ?? all.first
    }

    // MARK: Lifecycle
    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        updateStatusIcon()
        if selectedBundleID == nil { selectedBundleID = installedBrowsers().first?.bundleID }
        registerHotKeys()
    }

    // MARK: Global shortcuts (⌃⌥1–9 = browser no. N, ⌃⌥B = next browser)
    private var hotKeyRefs: [EventHotKeyRef?] = []
    private let numberKeyCodes: [UInt32] = [18, 19, 20, 21, 23, 22, 26, 28, 25] // 1...9

    private func registerHotKeys() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
            let me = Unmanaged<AppDelegate>.fromOpaque(userData!).takeUnretainedValue()
            DispatchQueue.main.async { me.handleHotKey(Int(hk.id)) }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)

        let mods = UInt32(controlKey | optionKey)
        func reg(_ code: UInt32, _ id: UInt32) {
            var ref: EventHotKeyRef?
            RegisterEventHotKey(code, mods, EventHotKeyID(signature: OSType(0x56454741), id: id),
                                GetApplicationEventTarget(), 0, &ref)
            hotKeyRefs.append(ref)
        }
        for (i, code) in numberKeyCodes.enumerated() { reg(code, UInt32(i + 1)) }
        reg(11, 100) // B = switch to next
    }

    private func handleHotKey(_ id: Int) {
        let all = installedBrowsers()
        guard !all.isEmpty else { return }
        if id == 100 {
            let idx = all.firstIndex { $0.bundleID == selectedBrowser?.bundleID } ?? -1
            select(all[(idx + 1) % all.count])
        } else if id >= 1, id <= all.count {
            select(all[id - 1])
        }
    }

    private func select(_ b: Browser) {
        selectedBundleID = b.bundleID
        updateStatusIcon()
        statusItem.button?.title = " " + b.name
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            self?.statusItem.button?.title = ""
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard let browser = selectedBrowser else { return }
        let config = NSWorkspace.OpenConfiguration()
        NSWorkspace.shared.open(urls, withApplicationAt: browser.url, configuration: config)
    }

    // MARK: Status item
    private func updateStatusIcon() {
        guard let button = statusItem.button else { return }
        if let b = selectedBrowser {
            let icon = b.icon
            icon.size = NSSize(width: 18, height: 18)
            button.image = icon
            button.toolTip = "Default browser: \(b.name)"
        } else {
            button.image = NSImage(systemSymbolName: "globe", accessibilityDescription: "Browser")
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let header = NSMenuItem(title: "Open links in:", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)

        let current = selectedBrowser?.bundleID
        for (i, b) in installedBrowsers().enumerated() {
            let item = NSMenuItem(title: b.name, action: #selector(pick(_:)),
                                  keyEquivalent: i < 9 ? String(i + 1) : "")
            item.keyEquivalentModifierMask = [.control, .option]
            item.target = self
            item.representedObject = b.bundleID
            item.image = b.icon
            item.state = (b.bundleID == current) ? .on : .off
            menu.addItem(item)
        }

        let next = NSMenuItem(title: "Switch to next browser", action: #selector(cycleNext), keyEquivalent: "b")
        next.keyEquivalentModifierMask = [.control, .option]
        next.target = self
        menu.addItem(next)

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
        selectedBundleID = sender.representedObject as? String
        updateStatusIcon()
    }

    @objc private func cycleNext() { handleHotKey(100) }

    private var isDefaultBrowser: Bool {
        guard let url = URL(string: "https://example.com"),
              let app = NSWorkspace.shared.urlForApplication(toOpen: url) else { return false }
        return Bundle(url: app)?.bundleIdentifier == ownID
    }

    @objc private func makeDefault() {
        let appURL = Bundle.main.bundleURL
        for scheme in ["http", "https"] {
            NSWorkspace.shared.setDefaultApplication(at: appURL, toOpenURLsWithScheme: scheme) { error in
                if let error { NSLog("Could not set default for \(scheme): \(error)") }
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
