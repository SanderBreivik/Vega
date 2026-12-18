import AppKit
import VegaCore

/// Optional update check against the project's GitHub releases. It only ever reads the latest release;
/// nothing about the user or their links is sent.
extension AppDelegate {
    private var lastCheckKey: String { "lastUpdateCheck" }

    var autoCheckUpdates: Bool {
        get { UserDefaults.standard.object(forKey: "autoCheckUpdates") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "autoCheckUpdates") }
    }

    var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    /// Checks at launch, at most once a day, and only if the user hasn't turned it off.
    func checkForUpdatesIfDue() {
        guard autoCheckUpdates else { return }
        if let last = UserDefaults.standard.object(forKey: lastCheckKey) as? Date,
           Date().timeIntervalSince(last) < 24 * 3600 { return }
        checkForUpdates(manual: false)
    }

    @objc func checkForUpdatesNow() { checkForUpdates(manual: true) }

    func checkForUpdates(manual: Bool) {
        var request = URLRequest(url: UpdateCheck.latestReleaseURL, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Vega", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
            DispatchQueue.main.async {
                guard let self else { return }
                guard error == nil, let response = response as? HTTPURLResponse,
                      response.statusCode == 200, response.url == UpdateCheck.latestReleaseURL,
                      let data, let release = UpdateCheck.parseRelease(data) else {
                    if manual { self.showUpdateAlert("Couldn't check for updates", "Please try again later.") }
                    return
                }
                UserDefaults.standard.set(Date(), forKey: self.lastCheckKey)
                if UpdateCheck.isNewer(release.version, than: self.currentVersion) {
                    self.availableUpdate = release
                    if manual { self.showAvailableUpdate(release) }
                } else {
                    self.availableUpdate = nil
                    if manual { self.showUpdateAlert("Vega is up to date", "You have version \(self.currentVersion).") }
                }
            }
        }.resume()
    }

    private func showAvailableUpdate(_ release: ReleaseInfo) {
        let command = "brew upgrade --cask SanderBreivik/vega/vega"
        let alert = NSAlert()
        alert.messageText = "Vega \(release.version) is available"
        alert.informativeText = "You have Vega \(currentVersion). If you installed Vega with Homebrew, run this command in Terminal. Otherwise, download the update from the release page."
        let field = NSTextField(labelWithString: command)
        field.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        field.isSelectable = true
        field.sizeToFit()
        alert.accessoryView = field
        alert.addButton(withTitle: "Open Release Page")
        alert.addButton(withTitle: "Copy Command")
        alert.addButton(withTitle: "Later").keyEquivalent = "\u{1b}"
        NSApp.activate(ignoringOtherApps: true)
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            NSWorkspace.shared.open(release.pageURL)
        case .alertSecondButtonReturn:
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(command, forType: .string)
        default:
            break
        }
    }

    private func showUpdateAlert(_ title: String, _ text: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    @objc func showUpdateOptions() {
        if let release = availableUpdate { showAvailableUpdate(release) }
    }

    @objc func toggleAutoCheck() { autoCheckUpdates.toggle() }
}
