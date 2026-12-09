import Foundation

/// "Links matching these conditions open in <browser> (<profile>)".
/// A rule can match the app the link came from, the website's domain, or both.
public struct Rule: Codable, Equatable {
    public var id: String
    public var sourceBundleID: String?
    public var sourceName: String?
    public var domain: String?
    public var targetBundleID: String
    public var targetName: String
    public var targetProfileID: String?
    public var targetProfileName: String?

    public init(id: String = UUID().uuidString, sourceBundleID: String? = nil, sourceName: String? = nil,
                domain: String? = nil, targetBundleID: String, targetName: String,
                targetProfileID: String? = nil, targetProfileName: String? = nil) {
        self.id = id
        self.sourceBundleID = sourceBundleID
        self.sourceName = sourceName
        self.domain = domain.map(Rule.normalize)
        self.targetBundleID = targetBundleID
        self.targetName = targetName
        self.targetProfileID = targetProfileID
        self.targetProfileName = targetProfileName
    }

    /// Lowercased, without scheme, "www." prefix, path or trailing dot: "https://www.GitHub.com/x" -> "github.com".
    public static func normalize(_ input: String) -> String {
        var s = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let r = s.range(of: "://") { s = String(s[r.upperBound...]) }
        if let slash = s.firstIndex(where: { $0 == "/" || $0 == "?" || $0 == "#" }) { s = String(s[..<slash]) }
        if s.hasPrefix("www.") { s = String(s.dropFirst(4)) }
        while s.hasSuffix(".") { s.removeLast() }
        return s
    }

    public var hasConditions: Bool { sourceBundleID != nil || !(domain ?? "").isEmpty }

    /// More conditions = more specific; used to pick the winning rule.
    var specificity: Int { (sourceBundleID != nil ? 1 : 0) + (!(domain ?? "").isEmpty ? 1 : 0) }

    public var title: String {
        var conditions: [String] = []
        if let s = sourceName ?? sourceBundleID { conditions.append("from \(s)") }
        if let d = domain, !d.isEmpty { conditions.append(d) }
        let target = targetProfileName.map { "\(targetName) — \($0)" } ?? targetName
        return "\(conditions.joined(separator: " · ")) → \(target)"
    }

    /// The domain matches the host itself or any of its subdomains.
    static func host(_ host: String?, matches domain: String) -> Bool {
        guard let host = host?.lowercased() else { return false }
        return host == domain || host.hasSuffix("." + domain)
    }

    public func matches(sourceBundleID source: String?, host: String?) -> Bool {
        guard hasConditions else { return false }
        if let required = sourceBundleID, required != source { return false }
        if let d = domain, !d.isEmpty, !Rule.host(host, matches: d) { return false }
        return true
    }
}

public extension Array where Element == Rule {
    /// The most specific matching rule (conditions on both source and domain beat just one); earlier rules win ties.
    func bestMatch(sourceBundleID: String?, host: String?) -> Rule? {
        enumerated()
            .filter { $0.element.matches(sourceBundleID: sourceBundleID, host: host) }
            .sorted { ($0.element.specificity, -$0.offset) > ($1.element.specificity, -$1.offset) }
            .first?.element
    }
}

/// Stores rules in UserDefaults as JSON.
public struct RuleStore {
    private let defaults: UserDefaults
    private let key = "rules"

    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    public func load() -> [Rule] {
        guard let data = defaults.data(forKey: key),
              let rules = try? JSONDecoder().decode([Rule].self, from: data) else { return [] }
        return rules
    }

    public func add(_ rule: Rule) {
        // Same conditions replace the old rule instead of creating a duplicate.
        var rules = load().filter { !($0.sourceBundleID == rule.sourceBundleID && $0.domain == rule.domain) }
        rules.append(rule)
        save(rules)
    }

    public func remove(id: String) { save(load().filter { $0.id != id }) }

    private func save(_ rules: [Rule]) {
        defaults.set(try? JSONEncoder().encode(rules), forKey: key)
    }
}
