import AppKit
import VegaCore

/// Rules: "links from app X and/or on website Y open in browser Z".
extension AppDelegate {
    @objc func addRule() {
        let entries = snapshot().entries
        guard !entries.isEmpty else { NSSound.beep(); return }

        // Source apps: running regular apps, plus the app behind the last link if it has quit.
        var sources: [(id: String, name: String)] = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { app in
                guard let id = app.bundleIdentifier, id != ownID else { return nil }
                return (id, app.localizedName ?? id)
            }
        if let id = lastLink?.sourceBundleID, id != ownID, !sources.contains(where: { $0.id == id }) {
            sources.append((id, lastLink?.sourceName ?? id))
        }
        sources.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }

        let width: CGFloat = 320
        func label(_ text: String, y: CGFloat) -> NSTextField {
            let l = NSTextField(labelWithString: text)
            l.frame = NSRect(x: 0, y: y, width: width, height: 16)
            return l
        }
        let sourcePopup = NSPopUpButton(frame: NSRect(x: 0, y: 144, width: width, height: 26))
        sourcePopup.addItem(withTitle: "Any app")
        sources.forEach { sourcePopup.addItem(withTitle: $0.name) }
        if let id = lastLink?.sourceBundleID, let i = sources.firstIndex(where: { $0.id == id }) {
            sourcePopup.selectItem(at: i + 1)
        }
        let domainField = NSTextField(frame: NSRect(x: 0, y: 92, width: width, height: 24))
        domainField.placeholderString = "e.g. github.com (leave empty for any site)"
        domainField.stringValue = lastLink?.host.map(Rule.normalize) ?? ""
        let targetPopup = NSPopUpButton(frame: NSRect(x: 0, y: 38, width: width, height: 26))
        entries.forEach { targetPopup.addItem(withTitle: $0.title) }

        let box = NSView(frame: NSRect(x: 0, y: 0, width: width, height: 200))
        [label("When the link comes from", y: 172), sourcePopup,
         label("and/or is on this website (includes subdomains)", y: 118), domainField,
         label("Open it in", y: 66), targetPopup].forEach(box.addSubview)

        let alert = NSAlert()
        alert.messageText = "Add a rule"
        alert.informativeText = "The most specific matching rule wins; links that match no rule use the browser selected in the menu."
        alert.accessoryView = box
        alert.addButton(withTitle: "Add")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        let source = sourcePopup.indexOfSelectedItem > 0 ? sources[sourcePopup.indexOfSelectedItem - 1] : nil
        let domain = Rule.normalize(domainField.stringValue)
        guard source != nil || !domain.isEmpty, targetPopup.indexOfSelectedItem >= 0 else {
            let warn = NSAlert()
            warn.messageText = "Pick an app or enter a website"
            warn.informativeText = "A rule needs at least one condition."
            warn.runModal()
            return
        }
        let target = entries[targetPopup.indexOfSelectedItem]
        RuleStore().add(Rule(sourceBundleID: source?.id, sourceName: source?.name,
                             domain: domain.isEmpty ? nil : domain,
                             targetBundleID: target.browser.bundleID, targetName: target.browser.name,
                             targetProfileID: target.profile?.id, targetProfileName: target.profile?.name))
    }

    @objc func removeRule(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        RuleStore().remove(id: id)
    }
}
