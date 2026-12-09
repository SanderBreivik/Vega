import AppKit
import Carbon.HIToolbox
import VegaCore

/// Registers global shortcuts with Carbon and runs the matching action on the main thread.
final class HotKeyManager {
    private var refs: [EventHotKeyRef] = []
    private var actions: [UInt32: () -> Void] = [:]
    private var handlerReady = false
    /// Display names of shortcuts that could not be registered (usually used by another app).
    private(set) var failed: [String] = []

    private func installHandlerIfNeeded() -> Bool {
        if handlerReady { return true }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
            guard let userData else { return OSStatus(eventNotHandledErr) }
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
            let me = Unmanaged<HotKeyManager>.fromOpaque(userData).takeUnretainedValue()
            let id = hk.id
            DispatchQueue.main.async { me.actions[id]?() }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
        handlerReady = (status == noErr)
        if !handlerReady { NSLog("Could not install hotkey handler: \(status)") }
        return handlerReady
    }

    /// Unregisters everything and registers the given shortcuts.
    func replaceAll(_ bindings: [(shortcut: Shortcut, action: () -> Void)]) {
        guard installHandlerIfNeeded() else { failed = ["all shortcuts"]; return }
        refs.forEach { UnregisterEventHotKey($0) }
        refs = []
        actions = [:]
        failed = []
        for (index, binding) in bindings.enumerated() {
            let id = UInt32(index + 1)
            var ref: EventHotKeyRef?
            let result = RegisterEventHotKey(binding.shortcut.keyCode, binding.shortcut.modifiers,
                                             EventHotKeyID(signature: OSType(0x56454741), id: id),
                                             GetApplicationEventTarget(), 0, &ref)
            if result == noErr, let ref {
                refs.append(ref)
                actions[id] = binding.action
            } else {
                NSLog("Could not register \(binding.shortcut.display): \(result)")
                failed.append(binding.shortcut.display)
            }
        }
    }
}
