import AppKit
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
    /// Stable identifier used for custom shortcuts.
    var id: String { ShortcutStore.entryID(bundleID: browser.bundleID, profileID: profile?.id) }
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

/// The most recent link Vega handled, used to pre-fill the "Add Rule" dialog.
struct LastLink {
    let host: String?
    let sourceBundleID: String?
    let sourceName: String?
    let inferred: Bool
    var decision: String? = nil
}
