import XCTest
@testable import VegaCore

final class WebLinkTests: XCTestCase {
    func testAcceptsWebHosts() throws {
        for value in ["HTTP://localhost:8080", "https://example.com.", "https://127.0.0.1",
                      "http://[::1]:8080", "https://blå.no/path?q=1#section"] {
            XCTAssertTrue(WebLink.isValid(try XCTUnwrap(URL(string: value))), value)
        }
    }

    func testRejectsNonWebLinksAndInvalidHosts() throws {
        for value in ["file:///tmp/page", "mailto:user@example.com", "custom://example.com",
                      "javascript:void(0)", "//example.com", "https:///path", "http:relative",
                      "https://.", "https://a..b", "https://-bad.example", "https://a%20b"] {
            XCTAssertFalse(WebLink.isValid(try XCTUnwrap(URL(string: value))), value)
        }
    }
}

final class LinkCleanerTests: XCTestCase {
    func testStripsKnownTrackingParametersAndKeepsOthers() {
        let url = URL(string: "https://example.com/p?id=7&utm_source=x&fbclid=abc&q=a%20b#frag")!
        XCTAssertEqual(LinkCleaner.clean(url).absoluteString, "https://example.com/p?id=7&q=a%20b#frag")
    }

    func testRemovesQueryEntirelyWhenOnlyTrackersRemain() {
        let url = URL(string: "https://example.com/p?utm_medium=a&gclid=b")!
        XCTAssertEqual(LinkCleaner.clean(url).absoluteString, "https://example.com/p")
    }

    func testLeavesCleanAndNonWebURLsUntouched() {
        let web = URL(string: "https://example.com/?a=1")!
        XCTAssertEqual(LinkCleaner.clean(web), web)
        let file = URL(string: "file:///tmp/a.html?utm_source=x")!
        XCTAssertEqual(LinkCleaner.clean(file), file)
    }
}

final class RuleTests: XCTestCase {
    private func rule(source: String? = nil, domain: String? = nil, target: String = "t") -> Rule {
        Rule(sourceBundleID: source, domain: domain, targetBundleID: target, targetName: target)
    }

    func testDomainMatchesSubdomainsButNotLookalikes() {
        let r = rule(domain: "github.com")
        XCTAssertTrue(r.matches(sourceBundleID: nil, host: "github.com"))
        XCTAssertTrue(r.matches(sourceBundleID: nil, host: "gist.GitHub.com"))
        XCTAssertFalse(r.matches(sourceBundleID: nil, host: "notgithub.com"))
        XCTAssertFalse(r.matches(sourceBundleID: nil, host: nil))
    }

    func testTrailingDotPreservesRuleAndOriginalURL() throws {
        let work = rule(domain: "example.com")
        for host in ["example.com.", "Sub.Example.com."] {
            let url = try XCTUnwrap(URL(string: "https://\(host)/page"))
            let decision = LinkDecision(url: url, rules: [work], sourceID: nil, inferred: false)
            XCTAssertEqual(decision.rule, work)
            XCTAssertEqual(decision.url.absoluteString, url.absoluteString)
        }
        XCTAssertFalse(work.matches(sourceBundleID: nil, host: "notexample.com."))
    }

    func testNormalizeDomainInput() {
        XCTAssertEqual(Rule.normalize(" https://www.GitHub.com/a/b?x=1 "), "github.com")
        XCTAssertEqual(Rule.normalize("teams.microsoft.com."), "teams.microsoft.com")
    }

    func testRuleWithoutConditionsNeverMatches() {
        XCTAssertFalse(rule().matches(sourceBundleID: "a", host: "b.com"))
    }

    func testRoutingDecidesEachURLSeparately() {
        let work = rule(domain: "work.example", target: "Edge")
        let personal = rule(domain: "home.example", target: "Chrome")
        let links = ["https://work.example", "https://home.example", "https://other.example"]
        let matches = links.map {
            LinkDecision(url: URL(string: $0)!, rules: [work, personal], sourceID: nil, inferred: false).rule
        }
        XCTAssertEqual(matches, [work, personal, nil])
    }

    func testSourceUncertaintyRespectsRuleOrder() {
        let app = rule(source: "copilot", target: "Edge")
        let site = rule(domain: "github.com", target: "Chrome")
        func decide(_ rules: [Rule], _ source: String?, _ inferred: Bool) -> LinkDecision {
            LinkDecision(url: URL(string: "https://github.com")!, rules: rules, sourceID: source, inferred: inferred)
        }
        XCTAssertTrue(decide([app, site], nil, false).uncertainSource)
        XCTAssertTrue(decide([app, site], "other", true).uncertainSource)
        XCTAssertEqual(decide([app, site], "copilot", true).rule, app)
        XCTAssertFalse(decide([app, site], "copilot", false).uncertainSource)
        XCTAssertFalse(decide([site, app], "copilot", true).uncertainSource)
        XCTAssertFalse(decide([rule(source: "app", domain: "other.example")], nil, false).uncertainSource)
    }

    func testFirstMatchWinsRegardlessOfSpecificity() {
        let sourceOnly = rule(source: "com.tinyspeck.slackmacgap", target: "A")
        let domainOnly = rule(domain: "github.com", target: "B")
        let both = rule(source: "com.tinyspeck.slackmacgap", domain: "github.com", target: "C")
        let rules = [sourceOnly, domainOnly, both]
        XCTAssertEqual(rules.bestMatch(sourceBundleID: "com.tinyspeck.slackmacgap", host: "github.com"), sourceOnly)
        XCTAssertEqual([both, sourceOnly].bestMatch(sourceBundleID: "com.tinyspeck.slackmacgap", host: "github.com"), both)
        XCTAssertEqual(rules.bestMatch(sourceBundleID: "other", host: "github.com")?.targetBundleID, "B")
        XCTAssertEqual(rules.bestMatch(sourceBundleID: "com.tinyspeck.slackmacgap", host: "example.com")?.targetBundleID, "A")
        XCTAssertNil(rules.bestMatch(sourceBundleID: "other", host: "example.com"))
    }

    func testWebKitIsNotTheSendingApp() {
        XCTAssertTrue(LinkSource.isRelay("com.apple.WebKit.WebContent"))
        XCTAssertTrue(LinkSource.isRelay("com.apple.WebKit.Networking"))
        XCTAssertFalse(LinkSource.isRelay("com.github.githubapp"))
        XCTAssertFalse(LinkSource.isRelay("com.apple.Safari"))
    }

    func testDragOrderAndStaleDrops() {
        let suite = "VegaTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = RuleStore(defaults: defaults)
        let a = rule(source: "app")
        let b = rule(source: "other")
        let c = rule(domain: "github.com")
        [a, b, c].forEach(store.add)
        store.reorder(ids: [c.id, a.id, b.id])
        XCTAssertEqual(store.load().bestMatch(sourceBundleID: "app", host: "github.com"), c)
        store.reorder(ids: [a.id, a.id, c.id])
        store.reorder(ids: [c.id, a.id])
        XCTAssertEqual(store.load(), [c, a, b])
        store.reorder(ids: [a.id, b.id, c.id])
        XCTAssertEqual(store.load(), [a, b, c])
    }

    func testInsertBeforeFirstCoveringRuleAndPreserveManualOrder() {
        let suite = "VegaTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = RuleStore(defaults: defaults)
        let other = rule(source: "other")
        let site = rule(domain: "github.com")
        let app = rule(source: "copilot")
        let both = rule(source: "copilot", domain: "docs.github.com")
        let docs = rule(domain: "docs.github.com")
        let unrelated = rule(domain: "notgithub.com")
        [other, site, app, both, docs, unrelated].forEach(store.add)
        XCTAssertEqual(store.load(), [other, both, docs, site, app, unrelated])
        store.move(id: both.id, direction: .down)
        let replacement = rule(source: "copilot", domain: "docs.github.com", target: "Edge")
        store.add(replacement)
        let nested = rule(source: "copilot", domain: "api.docs.github.com")
        store.add(nested)
        XCTAssertEqual(store.load(), [other, nested, docs, replacement, site, app, unrelated])
    }

    func testMovePersistsPriorityAndRespectsListBounds() {
        let suite = "VegaTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = RuleStore(defaults: defaults)
        let general = rule(source: "app", target: "Chrome")
        let exception = rule(source: "app", domain: "github.com", target: "Edge")
        store.add(general)
        store.add(exception)
        XCTAssertEqual(store.load(), [exception, general])
        store.move(id: exception.id, direction: .down)
        store.move(id: exception.id, direction: .up)
        store.move(id: exception.id, direction: .up)
        store.move(id: general.id, direction: .down)
        let saved = RuleStore(defaults: defaults).load()
        XCTAssertEqual(saved, [exception, general])
        XCTAssertEqual(saved.bestMatch(sourceBundleID: "app", host: "github.com"), exception)
        store.move(id: exception.id, direction: .down)
        XCTAssertEqual(store.load().bestMatch(sourceBundleID: "app", host: "github.com"), general)
    }

    func testEarlierRuleWinsTies() {
        let rules = [rule(domain: "a.com", target: "first"), rule(domain: "a.com", target: "second")]
        XCTAssertEqual(rules.bestMatch(sourceBundleID: nil, host: "a.com")?.targetBundleID, "first")
    }

    func testEditKeepsOrderAndRejectsConflicts() {
        let suite = "VegaTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = RuleStore(defaults: defaults)
        var first = rule(source: "com.github.githubapp", target: "com.microsoft.edgemac")
        let second = rule(domain: "github.com")
        store.add(first)
        store.add(second)
        XCTAssertEqual(store.load().bestMatch(sourceBundleID: "com.github.githubapp", host: "github.com"), first)
        first.targetProfileID = "Work"
        XCTAssertTrue(store.update(first))
        XCTAssertEqual(store.load(), [first, second])
        var conflict = second
        conflict.id = first.id
        XCTAssertFalse(store.update(conflict))
        XCTAssertEqual(store.load(), [first, second])
        store.remove(id: first.id)
        XCTAssertEqual(store.load(), [second])
    }

    func testStoreReplacesRuleWithSameConditions() {
        let defaults = UserDefaults(suiteName: "VegaTests-\(UUID().uuidString)")!
        let store = RuleStore(defaults: defaults)
        store.add(rule(domain: "a.com", target: "old"))
        store.add(rule(domain: "a.com", target: "new"))
        XCTAssertEqual(store.load().map(\.targetBundleID), ["new"])
        store.remove(id: store.load()[0].id)
        XCTAssertTrue(store.load().isEmpty)
    }
}

final class ShortcutAndUpdateTests: XCTestCase {
    func testShortcutDisplayAndValidity() {
        let s = Shortcut(keyCode: 11, modifiers: Shortcut.control | Shortcut.option, label: "b")
        XCTAssertEqual(s.display, "⌃⌥B")
        XCTAssertTrue(s.isValid)
        XCTAssertFalse(Shortcut(keyCode: 11, modifiers: Shortcut.shift, label: "b").isValid)
    }

    func testShortcutStoreRoundTrip() {
        let store = ShortcutStore(defaults: UserDefaults(suiteName: "VegaTests-\(UUID().uuidString)")!)
        let s = Shortcut(keyCode: 18, modifiers: Shortcut.command, label: "1")
        store.set(s, for: "next")
        XCTAssertEqual(store.load()["next"], s)
        store.set(nil, for: "next")
        XCTAssertNil(store.load()["next"])
    }

    func testVersionComparisonIsNumeric() {
        XCTAssertTrue(UpdateCheck.isNewer("1.10.0", than: "1.9.0"))
        XCTAssertTrue(UpdateCheck.isNewer("v1.2", than: "1.1.9"))
        XCTAssertFalse(UpdateCheck.isNewer("1.1.0", than: "1.1.0"))
        XCTAssertFalse(UpdateCheck.isNewer("1.0.9", than: "1.1.0"))
    }

    func testRejectsUntrustedOrMismatchedReleasePages() {
        let base = "https://github.com/SanderBreivik/Vega/releases/tag/"
        for url in ["http://github.com/SanderBreivik/Vega/releases/tag/v1.3.0",
                    "https://example.org/SanderBreivik/Vega/releases/tag/v1.3.0",
                    "https://github.com/other/Vega/releases/tag/v1.3.0",
                    base + "v1.4.0", base + "v1.3.0?redirect=x", "file:///tmp/release"] {
            let data = try! JSONSerialization.data(withJSONObject: ["tag_name": "v1.3.0", "html_url": url])
            XCTAssertNil(UpdateCheck.parseRelease(data))
        }
        let tag = "../other"
        let data = try! JSONSerialization.data(withJSONObject: ["tag_name": tag, "html_url": base + tag])
        XCTAssertNil(UpdateCheck.parseRelease(data))
    }

    func testParsesGitHubReleaseJSON() {
        let json = #"{"tag_name":"v1.3.0","html_url":"https://github.com/SanderBreivik/Vega/releases/tag/v1.3.0"}"#
        let info = UpdateCheck.parseRelease(Data(json.utf8))
        XCTAssertEqual(info?.version, "1.3.0")
        XCTAssertEqual(info?.pageURL.lastPathComponent, "v1.3.0")
        XCTAssertNil(UpdateCheck.parseRelease(Data("{}".utf8)))
    }
}
