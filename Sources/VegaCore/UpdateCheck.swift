import Foundation

public struct ReleaseInfo: Equatable {
    public let version: String
    public let pageURL: URL
}

public enum UpdateCheck {
    public static let latestReleaseURL = URL(string: "https://api.github.com/repos/SanderBreivik/Vega/releases/latest")!

    /// Parses GitHub's "latest release" JSON.
    public static func parseRelease(_ data: Data) -> ReleaseInfo? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = json["tag_name"] as? String,
              tag.range(of: #"\Av?[0-9]+\.[0-9]+\.[0-9]+\z"#, options: .regularExpression) != nil,
              let page = URL(string: "https://github.com/SanderBreivik/Vega/releases/tag/\(tag)"),
              json["html_url"] as? String == page.absoluteString else { return nil }
        return ReleaseInfo(version: tag.hasPrefix("v") ? String(tag.dropFirst()) : tag, pageURL: page)
    }

    /// True if `remote` is a higher version than `local` (compared numerically, so 1.10.0 > 1.9.0).
    public static func isNewer(_ remote: String, than local: String) -> Bool {
        func parts(_ v: String) -> [Int] {
            v.trimmingCharacters(in: CharacterSet(charactersIn: "vV ")).split(separator: ".").map { Int($0) ?? 0 }
        }
        let r = parts(remote), l = parts(local)
        for i in 0..<max(r.count, l.count) {
            let a = i < r.count ? r[i] : 0, b = i < l.count ? l[i] : 0
            if a != b { return a > b }
        }
        return false
    }
}
