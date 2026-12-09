import AppKit
import VegaCore

/// Global shortcuts. Defaults: ⌃⌥1–9 pick the Nth row, ⌃⌥B switches to the next row.
/// Every row (and "next") can also get a custom shortcut, which replaces a colliding default.
extension AppDelegate {
    static let defaultNext = Shortcut(keyCode: 11, modifiers: Shortcut.control | Shortcut.option, label: "B")
    private static let numberKeyCodes: [UInt32] = [18, 19, 20, 21, 23, 22, 26, 28, 25] // 1...9

    static func defaultShortcut(position i: Int) -> Shortcut? {
        guard i >= 0, i < numberKeyCodes.count else { return nil }
        return Shortcut(keyCode: numberKeyCodes[i], modifiers: Shortcut.control | Shortcut.option, label: String(i + 1))
    }

    private func identity(_ s: Shortcut) -> String { "\(s.keyCode)-\(s.modifiers)" }

    func rebuildHotKeys() {
        let custom = ShortcutStore().load()
        var bindings: [(shortcut: Shortcut, action: () -> Void)] = []
        var taken = Set<String>()

        let next = custom["next"] ?? Self.defaultNext
        bindings.append((next, { [weak self] in self?.cycleNext() }))
        taken.insert(identity(next))

        for (id, shortcut) in custom where id != "next" && !taken.contains(identity(shortcut)) {
            bindings.append((shortcut, { [weak self] in self?.selectEntry(id: id) }))
            taken.insert(identity(shortcut))
        }
        for i in 0..<9 {
            guard let d = Self.defaultShortcut(position: i), !taken.contains(identity(d)) else { continue }
            bindings.append((d, { [weak self] in self?.selectPosition(i) }))
        }
        hotKeys.replaceAll(bindings)
    }

    // MARK: Actions run by shortcuts
    @objc func cycleNext() {
        let snap = snapshot()
        guard !snap.entries.isEmpty else { return }
        let idx = snap.entries.firstIndex(where: snap.isCurrent) ?? -1
        select(snap.entries[(idx + 1) % snap.entries.count])
    }

    func selectPosition(_ i: Int) {
        let entries = snapshot().entries
        if i < entries.count { select(entries[i]) }
    }

    func selectEntry(id: String) {
        if let e = snapshot().entries.first(where: { $0.id == id }) { select(e) }
    }

    /// The shortcut shown for a row: its custom one, else the positional default.
    func shortcut(for entry: Entry, position: Int, custom: [String: Shortcut]) -> Shortcut? {
        if let s = custom[entry.id] { return s }
        guard let d = Self.defaultShortcut(position: position) else { return nil }
        // A custom shortcut elsewhere may have taken over this default.
        return custom.values.contains(where: { identity($0) == identity(d) }) ? nil : d
    }

    // MARK: Recording
    @objc func editShortcut(_ sender: NSMenuItem) {
        guard let parts = sender.representedObject as? [String], parts.count == 2 else { return }
        recordShortcut(id: parts[0], name: parts[1])
    }

    private func carbonModifiers(_ flags: NSEvent.ModifierFlags) -> UInt32 {
        var m: UInt32 = 0
        if flags.contains(.control) { m |= Shortcut.control }
        if flags.contains(.option) { m |= Shortcut.option }
        if flags.contains(.shift) { m |= Shortcut.shift }
        if flags.contains(.command) { m |= Shortcut.command }
        return m
    }

    private func recordShortcut(id: String, name: String) {
        let store = ShortcutStore()
        let hasCustom = store.load()[id] != nil
        let alert = NSAlert()
        alert.messageText = "Shortcut for “\(name)”"
        alert.informativeText = "Press the new key combination. It needs ⌃, ⌥ or ⌘. Press Esc to cancel."
        alert.addButton(withTitle: "Cancel")
        if hasCustom { alert.addButton(withTitle: "Reset to default") }

        var captured: Shortcut?
        let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            if event.keyCode == 53 { NSApp.abortModal(); return nil } // Esc
            let shortcut = Shortcut(keyCode: UInt32(event.keyCode), modifiers: self.carbonModifiers(event.modifierFlags),
                                    label: event.charactersIgnoringModifiers ?? "")
            guard shortcut.isValid else { NSSound.beep(); return nil }
            captured = shortcut
            NSApp.stopModal(withCode: NSApplication.ModalResponse(rawValue: 2000))
            return nil
        }
        NSApp.activate(ignoringOtherApps: true)
        let response = alert.runModal()
        if let monitor { NSEvent.removeMonitor(monitor) }

        if let shortcut = captured {
            let others = store.load().filter { $0.key != id }.values
            if others.contains(where: { identity($0) == identity(shortcut) }) {
                let warn = NSAlert()
                warn.messageText = "\(shortcut.display) is already used by another Vega shortcut"
                warn.runModal()
                return
            }
            store.set(shortcut, for: id)
        } else if hasCustom, response == .alertSecondButtonReturn {
            store.set(nil, for: id)
        } else {
            return
        }
        rebuildHotKeys()
    }
}
