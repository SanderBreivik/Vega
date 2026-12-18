import AppKit
import SwiftUI
import UniformTypeIdentifiers
import VegaCore

private final class SourcePopup: NSPopUpButton {
    var excludedID: String?

    func addSource(id: String, name: String) -> NSMenuItem {
        if let item = itemArray.first(where: { $0.representedObject as? String == id }) {
            return item
        }
        let item = NSMenuItem(title: name, action: nil, keyEquivalent: "")
        item.representedObject = id
        item.toolTip = id
        menu?.addItem(item)
        return item
    }

    @objc func browse() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = FileManager.default.urls(for: .applicationDirectory, in: .localDomainMask).first
        panel.prompt = "Choose"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let id = Bundle(url: url)?.bundleIdentifier, !id.isEmpty, id != excludedID else {
            let warning = NSAlert()
            warning.messageText = "Choose another app"
            warning.informativeText = "Vega needs an app other than itself with a bundle identifier."
            warning.runModal()
            return
        }
        let displayName = FileManager.default.displayName(atPath: url.path)
        let name = displayName.hasSuffix(".app") ? String(displayName.dropLast(4)) : displayName
        select(addSource(id: id, name: name))
    }
}

/// Rules: "links from app X and/or on website Y open in browser Z".
extension AppDelegate {
    @objc func manageRules() {
        let alert = NSAlert()
        alert.messageText = "Manage Rules"
        alert.informativeText = "The first matching rule wins. Drag rows or use the arrows to move exceptions above broader rules."
        if let last = lastLink, let decision = last.decision {
            let source = last.sourceName ?? last.sourceBundleID ?? "Unknown"
            alert.informativeText += "\n\nLast link · " + (last.inferred ? "Estimated source: " : "Source: ") + source + "\n" + decision
        } else {
            alert.informativeText += "\n\nNo web links received since launch."
        }
        let view = NSHostingView(rootView: RuleManager(edit: editRule))
        view.frame = NSRect(x: 0, y: 0, width: 600, height: 340)
        alert.accessoryView = view
        alert.addButton(withTitle: "Done")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    @objc func addRule() { editRule(nil) }

    private func editRule(_ existing: Rule?) {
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

        let width: CGFloat = 360
        func label(_ text: String, y: CGFloat) -> NSTextField {
            let l = NSTextField(labelWithString: text)
            l.frame = NSRect(x: 0, y: y, width: width, height: 16)
            return l
        }
        let sourcePopup = SourcePopup(frame: NSRect(x: 0, y: 144, width: width - 92, height: 26))
        sourcePopup.excludedID = ownID
        sourcePopup.addItem(withTitle: "Any app")
        for source in sources {
            let item = sourcePopup.addSource(id: source.id, name: source.name)
            if existing == nil && source.id == lastLink?.sourceBundleID { sourcePopup.select(item) }
        }
        if let id = existing?.sourceBundleID {
            sourcePopup.select(sourcePopup.addSource(id: id, name: existing?.sourceName ?? id))
        }
        let browse = NSButton(title: "Browse…", target: sourcePopup, action: #selector(SourcePopup.browse))
        browse.frame = NSRect(x: width - 90, y: 142, width: 94, height: 30)
        let domainField = NSTextField(frame: NSRect(x: 0, y: 92, width: width, height: 24))
        domainField.placeholderString = "e.g. github.com (leave empty for any site)"
        domainField.stringValue = existing == nil ? (lastLink?.host.map(Rule.normalize) ?? "") : (existing?.domain ?? "")
        let targetPopup = NSPopUpButton(frame: NSRect(x: 0, y: 38, width: width, height: 26))
        for entry in entries {
            targetPopup.menu?.addItem(withTitle: entry.title, action: nil, keyEquivalent: "")
        }
        if let existing {
            if let index = entries.firstIndex(where: {
                $0.browser.bundleID == existing.targetBundleID && $0.profile?.id == existing.targetProfileID
            }) {
                targetPopup.selectItem(at: index)
            } else {
                // Preserve a hidden browser or unavailable profile until explicitly changed.
                let name = existing.targetName + (existing.targetProfileName.map { " — " + $0 } ?? "")
                targetPopup.addItem(withTitle: name + " (saved)")
                targetPopup.selectItem(at: entries.count)
            }
        } else {
            targetPopup.selectItem(at: 0)
        }

        let box = NSView(frame: NSRect(x: 0, y: 0, width: width, height: 200))
        [label("When the link comes from", y: 172), sourcePopup, browse,
         label("and/or is on this website (includes subdomains)", y: 118), domainField,
         label("Open it in", y: 66), targetPopup].forEach(box.addSubview)

        let alert = NSAlert()
        alert.messageText = existing == nil ? "Add a rule" : "Edit rule"
        alert.informativeText = existing == nil
            ? "New exceptions go above broader rules. The first matching rule wins."
            : "Editing keeps this rule in place. The first matching rule wins."
        alert.accessoryView = box
        alert.addButton(withTitle: existing == nil ? "Add" : "Save")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        while alert.runModal() == .alertFirstButtonReturn {
            let sourceID = sourcePopup.selectedItem?.representedObject as? String
            let domain = Rule.normalize(domainField.stringValue)
            guard sourceID != nil || !domain.isEmpty, targetPopup.indexOfSelectedItem >= 0 else {
                let warn = NSAlert()
                warn.messageText = "Pick an app or enter a website"
                warn.informativeText = "A rule needs at least one condition."
                warn.runModal()
                continue
            }
            var rule = existing ?? Rule(targetBundleID: "", targetName: "")
            rule.sourceBundleID = sourceID
            rule.sourceName = sourceID == nil ? nil : sourcePopup.titleOfSelectedItem
            rule.domain = domain.isEmpty ? nil : domain
            let index = targetPopup.indexOfSelectedItem
            if entries.indices.contains(index) {
                let target = entries[index]
                rule.targetBundleID = target.browser.bundleID
                rule.targetName = target.browser.name
                rule.targetProfileID = target.profile?.id
                rule.targetProfileName = target.profile?.name
            }
            if existing == nil {
                RuleStore().add(rule)
                return
            }
            if RuleStore().update(rule) { return }
            let warning = NSAlert()
            warning.messageText = "Could not save this rule"
            warning.informativeText = "Check whether another rule already uses this app and website."
            warning.runModal()
        }
    }
}

private final class RuleList: ObservableObject {
    @Published var rules = RuleStore().load()
}

private struct RuleManager: View {
    let edit: (Rule?) -> Void
    @StateObject private var list = RuleList()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if list.rules.isEmpty {
                Text("No rules yet. Add a rule to open links in a specific browser.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(list.rules, id: \.id) { rule in
                        HStack(spacing: 12) {
                            Image(systemName: "line.3.horizontal")
                                .foregroundStyle(.secondary)
                                .help("Drag to reorder")
                            HStack(spacing: 4) {
                                Button { move(rule, .up) } label: {
                                    Image(systemName: "arrow.up")
                                }
                                .disabled(rule.id == list.rules.first?.id)
                                .help("Move up")
                                .accessibilityLabel("Move rule up")
                                Button { move(rule, .down) } label: {
                                    Image(systemName: "arrow.down")
                                }
                                .disabled(rule.id == list.rules.last?.id)
                                .help("Move down")
                                .accessibilityLabel("Move rule down")
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                Text(rule.sourceName ?? rule.sourceBundleID ?? "Any app").bold()
                                Text(rule.domain ?? "Any website").foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            Image(systemName: "arrow.right").foregroundStyle(.secondary)
                            Text(rule.targetName + (rule.targetProfileName.map { " — " + $0 } ?? ""))
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Button("Edit…") { showEditor(rule) }
                            Button(role: .destructive) {
                                delete(rule)
                            } label: {
                                Image(systemName: "trash")
                            }
                            .help("Delete rule")
                            .accessibilityLabel("Delete rule")
                        }
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .onMove { offsets, destination in
                        var ids = list.rules.map(\.id)
                        ids.move(fromOffsets: offsets, toOffset: destination)
                        let store = RuleStore()
                        store.reorder(ids: ids)
                        list.rules = store.load()
                    }
                }
                .listStyle(.inset)
                .buttonStyle(.bordered)
            }
            Button("Add Rule…") { showEditor(nil) }
        }
    }

    private func move(_ rule: Rule, _ direction: RuleStore.Direction) {
        let store = RuleStore()
        store.move(id: rule.id, direction: direction)
        withAnimation(.easeInOut(duration: 0.15)) { list.rules = store.load() }
    }

    private func showEditor(_ rule: Rule?) {
        edit(rule)
        list.rules = RuleStore().load()
    }

    private func delete(_ rule: Rule) {
        let alert = NSAlert()
        alert.messageText = "Delete this rule?"
        alert.informativeText = rule.title
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Delete").hasDestructiveAction = true
        guard alert.runModal() == .alertSecondButtonReturn else { return }
        RuleStore().remove(id: rule.id)
        list.rules = RuleStore().load()
    }
}
