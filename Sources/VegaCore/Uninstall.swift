import Foundation

public enum Uninstall {
    public enum Installation: Equatable {
        case homebrew(URL), standalone, separateCopy, uncertain
    }

    public static func installation(of app: URL, prefixes: [String]? = nil) -> Installation {
        let files = FileManager.default
        let roots = prefixes ?? ["/opt/homebrew", "/usr/local"]
        let current = app.resolvingSymlinksInPath().path
        var foundOtherCopy = false
        var unclear = false
        for root in Set(roots) {
            let cask = URL(fileURLWithPath: root).appendingPathComponent("Caskroom/vega")
            let versions: [URL]
            do {
                versions = try files.contentsOfDirectory(at: cask, includingPropertiesForKeys: nil,
                                                         options: .skipsHiddenFiles)
            } catch CocoaError.fileReadNoSuchFile {
                continue
            } catch {
                unclear = true
                continue
            }
            var foundTarget = false
            for version in versions {
                let link = version.appendingPathComponent("Vega.app")
                guard files.fileExists(atPath: link.path) else { continue }
                foundTarget = true
                if link.resolvingSymlinksInPath().path == current {
                    // Never execute a command from PATH or from the receipt itself.
                    let brew = URL(fileURLWithPath: root).appendingPathComponent("bin/brew")
                    let receipt = cask.appendingPathComponent(".metadata/INSTALL_RECEIPT.json")
                    guard let data = try? Data(contentsOf: receipt),
                          let info = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                          let source = info["source"] as? [String: Any],
                          (source["tap"] as? String)?.lowercased() == "sanderbreivik/vega",
                          files.isExecutableFile(atPath: brew.path) else { return .uncertain }
                    return .homebrew(brew)
                }
                foundOtherCopy = true
            }
            if !foundTarget { unclear = true }
        }
        if unclear { return .uncertain }
        return foundOtherCopy ? .separateCopy : .standalone
    }

    public static func arguments(deleteData: Bool) -> [String] {
        ["uninstall", "--cask"] + (deleteData ? ["--zap"] : []) + ["SanderBreivik/vega/vega"]
    }

    public static func command(deleteData: Bool) -> String {
        (["brew"] + arguments(deleteData: deleteData)).joined(separator: " ")
    }

    public static func process(brew: URL, deleteData: Bool) -> Process {
        let process = Process()
        process.executableURL = brew
        process.arguments = arguments(deleteData: deleteData)
        process.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
        process.environment = [
            "HOME": FileManager.default.homeDirectoryForCurrentUser.path,
            "USER": NSUserName(),
            "PATH": brew.deletingLastPathComponent().path + ":/usr/bin:/bin:/usr/sbin:/sbin",
            "HOMEBREW_NO_AUTO_UPDATE": "1",
            "HOMEBREW_NO_INSTALL_CLEANUP": "1",
            "HOMEBREW_NO_AUTOREMOVE": "1",
            "HOMEBREW_NO_ANALYTICS": "1",
            "NONINTERACTIVE": "1"
        ]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        return process
    }

    /// Only target Vega-owned directories. Browser profiles live outside this list.
    public static func removeCaches(in library: URL) throws {
        let files = FileManager.default
        for folder in ["Caches", "HTTPStorages"] {
            let parent = library.appendingPathComponent(folder, isDirectory: true)
            let target = parent.appendingPathComponent("app.vega.Vega", isDirectory: true)
            guard files.fileExists(atPath: target.path) else { continue }
            guard parent.resolvingSymlinksInPath().deletingLastPathComponent().standardizedFileURL.path
                    == library.resolvingSymlinksInPath().standardizedFileURL.path else {
                throw CocoaError(.fileWriteNoPermission)
            }
            try files.removeItem(at: target)
        }
    }
}
