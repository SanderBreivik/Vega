import Foundation

/// A global keyboard shortcut. `modifiers` uses Carbon's bit values so it can go straight to RegisterEventHotKey.
public struct Shortcut: Codable, Equatable {
    public static let command: UInt32 = 0x100
    public static let shift: UInt32 = 0x200
    public static let option: UInt32 = 0x800
    public static let control: UInt32 = 0x1000

    public var keyCode: UInt32
    public var modifiers: UInt32
    /// The key's printed character, e.g. "B" or "1", used only for display.
    public var label: String

    public init(keyCode: UInt32, modifiers: UInt32, label: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.label = label.uppercased()
    }

    /// A global shortcut needs at least one of ⌃ ⌥ ⌘, otherwise it would swallow normal typing.
    public var isValid: Bool { modifiers & (Shortcut.control | Shortcut.option | Shortcut.command) != 0 }

    public var display: String {
        var s = ""
        if modifiers & Shortcut.control != 0 { s += "⌃" }
        if modifiers & Shortcut.option != 0 { s += "⌥" }
        if modifiers & Shortcut.shift != 0 { s += "⇧" }
        if modifiers & Shortcut.command != 0 { s += "⌘" }
        return s + label
    }
}

/// Custom shortcuts, keyed by an identifier such as "next" or "com.google.Chrome|Profile 1".
public struct ShortcutStore {
    private let defaults: UserDefaults
    private let key = "customShortcuts"

    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    public func load() -> [String: Shortcut] {
        guard let data = defaults.data(forKey: key),
              let map = try? JSONDecoder().decode([String: Shortcut].self, from: data) else { return [:] }
        return map
    }

    public func set(_ shortcut: Shortcut?, for id: String) {
        var map = load()
        map[id] = shortcut
        defaults.set(try? JSONEncoder().encode(map), forKey: key)
    }

    public static func entryID(bundleID: String, profileID: String?) -> String {
        "\(bundleID)|\(profileID ?? "")"
    }
}
