import Foundation

struct Profile: Equatable {
    let id: String    // Chromium: profile directory ("Default", "Profile 1"); Firefox: profile name
    let name: String  // Display name
}

enum ProfileKind { case chromium, firefox }

/// Finds browser profiles by reading each browser's own data files.
/// Safari is intentionally unsupported: it has no way to open a URL in a given profile.
enum Profiles {
    // Bundle ID -> folder inside ~/Library/Application Support
    private static let chromiumDirs: [String: String] = [
        "com.google.Chrome": "Google/Chrome",
        "com.google.Chrome.beta": "Google/Chrome Beta",
        "com.google.Chrome.dev": "Google/Chrome Dev",
        "com.google.Chrome.canary": "Google/Chrome Canary",
        "com.microsoft.edgemac": "Microsoft Edge",
        "com.microsoft.edgemac.Beta": "Microsoft Edge Beta",
        "com.microsoft.edgemac.Dev": "Microsoft Edge Dev",
        "com.microsoft.edgemac.Canary": "Microsoft Edge Canary",
        "com.brave.Browser": "BraveSoftware/Brave-Browser",
        "com.brave.Browser.beta": "BraveSoftware/Brave-Browser-Beta",
        "com.brave.Browser.nightly": "BraveSoftware/Brave-Browser-Nightly",
        "com.vivaldi.Vivaldi": "Vivaldi",
        "company.thebrowser.Browser": "Arc/User Data",
        "org.chromium.Chromium": "Chromium",
    ]
    private static let firefoxIDs: Set<String> = [
        "org.mozilla.firefox", "org.mozilla.firefoxdeveloperedition", "org.mozilla.nightly",
    ]

    private static var appSupport: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
    }

    /// True when the browser's profile data exists but macOS denied Vega access to read it.
    static func accessDenied(for bundleID: String) -> Bool {
        let file: URL
        switch kind(for: bundleID) {
        case .chromium: file = appSupport.appendingPathComponent(chromiumDirs[bundleID]!).appendingPathComponent("Local State")
        case .firefox: file = appSupport.appendingPathComponent("Firefox/profiles.ini")
        case nil: return false
        }
        do { _ = try Data(contentsOf: file); return false }
        catch let e as NSError {
            let posix = (e.userInfo[NSUnderlyingErrorKey] as? NSError)?.code
            return e.code == NSFileReadNoPermissionError || posix == Int(EPERM) || posix == Int(EACCES)
        }
    }

    static func kind(for bundleID: String) -> ProfileKind? {
        if chromiumDirs[bundleID] != nil { return .chromium }
        if firefoxIDs.contains(bundleID) { return .firefox }
        return nil
    }

    /// Discovered profiles plus any the user added by hand.
    static func profiles(for bundleID: String) -> [Profile] {
        let found = discoveredProfiles(for: bundleID)
        let extra = manualProfiles(for: bundleID).filter { m in !found.contains { $0.id == m.id } }
        return found + extra
    }

    // MARK: Manually added profiles (works without any macOS permission)
    private static let manualKey = "manualProfiles"
    static func manualProfiles(for bundleID: String) -> [Profile] {
        let all = UserDefaults.standard.dictionary(forKey: manualKey) as? [String: [[String: String]]] ?? [:]
        return (all[bundleID] ?? []).compactMap {
            guard let id = $0["id"], let name = $0["name"] else { return nil }
            return Profile(id: id, name: name)
        }
    }
    static func addManualProfile(_ p: Profile, for bundleID: String) {
        var all = UserDefaults.standard.dictionary(forKey: manualKey) as? [String: [[String: String]]] ?? [:]
        var list = all[bundleID] ?? []
        list.removeAll { $0["id"] == p.id }
        list.append(["id": p.id, "name": p.name])
        all[bundleID] = list
        UserDefaults.standard.set(all, forKey: manualKey)
    }
    static func removeManualProfile(id: String, for bundleID: String) {
        var all = UserDefaults.standard.dictionary(forKey: manualKey) as? [String: [[String: String]]] ?? [:]
        all[bundleID]?.removeAll { $0["id"] == id }
        UserDefaults.standard.set(all, forKey: manualKey)
    }

    private static func discoveredProfiles(for bundleID: String) -> [Profile] {
        let fresh: [Profile]
        switch kind(for: bundleID) {
        case .chromium: fresh = chromiumProfiles(dir: chromiumDirs[bundleID]!)
        case .firefox: fresh = firefoxProfiles()
        case nil: return []
        }
        if !fresh.isEmpty { saveCache(fresh, for: bundleID); return fresh }
        // Reading failed (e.g. access revoked): fall back to the last successful read.
        return loadCache(for: bundleID)
    }

    private static let cacheKey = "profileCache"
    private static func saveCache(_ list: [Profile], for bundleID: String) {
        var all = UserDefaults.standard.dictionary(forKey: cacheKey) as? [String: [[String: String]]] ?? [:]
        all[bundleID] = list.map { ["id": $0.id, "name": $0.name] }
        UserDefaults.standard.set(all, forKey: cacheKey)
    }
    private static func loadCache(for bundleID: String) -> [Profile] {
        let all = UserDefaults.standard.dictionary(forKey: cacheKey) as? [String: [[String: String]]] ?? [:]
        return (all[bundleID] ?? []).compactMap {
            guard let id = $0["id"], let name = $0["name"] else { return nil }
            return Profile(id: id, name: name)
        }
    }

    /// Command line arguments that open `urls` in the given profile.
    static func arguments(for bundleID: String, profile: Profile, urls: [URL]) -> [String]? {
        let list = urls.map(\.absoluteString)
        switch kind(for: bundleID) {
        case .chromium: return ["--profile-directory=\(profile.id)"] + list
        case .firefox: return ["-P", profile.id] + list.flatMap { ["-new-tab", $0] }
        case nil: return nil
        }
    }

    // MARK: Chromium — "Local State" JSON, profile.info_cache
    private static func chromiumProfiles(dir: String) -> [Profile] {
        let file = appSupport.appendingPathComponent(dir).appendingPathComponent("Local State")
        guard let data = try? Data(contentsOf: file),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let cache = (json["profile"] as? [String: Any])?["info_cache"] as? [String: Any]
        else { return [] }
        return cache.compactMap { id, value in
            let name = (value as? [String: Any])?["name"] as? String ?? id
            return Profile(id: id, name: name)
        }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    // MARK: Firefox — profiles.ini, sections [ProfileN] with Name=
    private static func firefoxProfiles() -> [Profile] {
        let file = appSupport.appendingPathComponent("Firefox/profiles.ini")
        guard let text = try? String(contentsOf: file, encoding: .utf8) else { return [] }
        var result: [Profile] = []
        var inProfile = false
        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("[") { inProfile = line.hasPrefix("[Profile") }
            else if inProfile, line.hasPrefix("Name=") {
                let name = String(line.dropFirst("Name=".count))
                result.append(Profile(id: name, name: name))
            }
        }
        return result
    }
}
