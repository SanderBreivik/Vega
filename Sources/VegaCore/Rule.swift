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

    public var title: String {
        var conditions: [String] = []
        if let s = sourceName ?? sourceBundleID { conditions.append("from \(s)") }
        if let d = domain, !d.isEmpty { conditions.append(d) }
        let target = targetProfileName.map { "\(targetName) — \($0)" } ?? targetName
        return "\(conditions.joined(separator: " · ")) → \(target)"
    }

    /// The domain matches the host itself or any of its subdomains.
    static func host(_ host: String?, matches domain: String) -> Bool {
        guard var host = host?.lowercased() else { return false }
        if host.hasSuffix(".") { host.removeLast() }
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
    /// The order shown in Manage Rules is the routing priority.
    func bestMatch(sourceBundleID: String?, host: String?) -> Rule? {
        first { $0.matches(sourceBundleID: sourceBundleID, host: host) }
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
        var rules = load()
        if let index = rules.firstIndex(where: { $0.sourceBundleID == rule.sourceBundleID && $0.domain == rule.domain }) {
            rules[index] = rule
        } else {
            // A rule matching these conditions already covers every link the new rule handles.
            // Insert before the first such rule without reordering existing rows.
            let index = rules.firstIndex { $0.matches(sourceBundleID: rule.sourceBundleID, host: rule.domain) }
            rules.insert(rule, at: index ?? rules.endIndex)
        }
        save(rules)
    }

    /// Apply the displayed order without losing concurrent edits or additions.
    public func reorder(ids: [String]) {
        let rules = load()
        guard ids.count == rules.count, Set(ids).count == ids.count,
              Set(ids) == Set(rules.map(\.id)) else { return }
        let byID = Dictionary(uniqueKeysWithValues: rules.map { ($0.id, $0) })
        save(ids.compactMap { byID[$0] })
    }

    public enum Direction { case up, down }

    public func move(id: String, direction: Direction) {
        var rules = load()
        guard let index = rules.firstIndex(where: { $0.id == id }) else { return }
        let neighbor = index + (direction == .up ? -1 : 1)
        guard rules.indices.contains(neighbor) else { return }
        rules.swapAt(index, neighbor)
        save(rules)
    }

    /// Keep priority stable and never overwrite a different rule on edit.
    public func update(_ rule: Rule) -> Bool {
        var rules = load()
        guard let index = rules.firstIndex(where: { $0.id == rule.id }),
              !rules.contains(where: {
                  $0.id != rule.id && $0.sourceBundleID == rule.sourceBundleID && $0.domain == rule.domain
              }) else { return false }
        rules[index] = rule
        save(rules)
        return true
    }

    public func remove(id: String) { save(load().filter { $0.id != id }) }

    private func save(_ rules: [Rule]) {
        defaults.set(try? JSONEncoder().encode(rules), forKey: key)
    }
}

/// A decision belongs to one URL, even when macOS delivers several at once.
public struct LinkDecision {
    public let url: URL
    public let rule: Rule?
    public let uncertainSource: Bool

    public init(url: URL, rules: [Rule], sourceID: String?, inferred: Bool) {
        self.url = url
        let host = url.host
        rule = rules.bestMatch(sourceBundleID: host == nil ? nil : sourceID, host: host)
        // Only ask if knowing the sender could change the winning rule.
        uncertainSource = host != nil && (inferred || sourceID == nil) &&
            rules.first { $0.matches(sourceBundleID: $0.sourceBundleID, host: host) }?.sourceBundleID != nil
    }
}
