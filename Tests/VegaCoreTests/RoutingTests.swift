import XCTest
@testable import VegaCore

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

    func testNormalizeDomainInput() {
        XCTAssertEqual(Rule.normalize(" https://www.GitHub.com/a/b?x=1 "), "github.com")
        XCTAssertEqual(Rule.normalize("teams.microsoft.com."), "teams.microsoft.com")
    }

    func testRuleWithoutConditionsNeverMatches() {
        XCTAssertFalse(rule().matches(sourceBundleID: "a", host: "b.com"))
    }

    func testMostSpecificRuleWins() {
        let sourceOnly = rule(source: "com.tinyspeck.slackmacgap", target: "A")
        let domainOnly = rule(domain: "github.com", target: "B")
        let both = rule(source: "com.tinyspeck.slackmacgap", domain: "github.com", target: "C")
        let rules = [sourceOnly, domainOnly, both]
        XCTAssertEqual(rules.bestMatch(sourceBundleID: "com.tinyspeck.slackmacgap", host: "github.com")?.targetBundleID, "C")
        XCTAssertEqual(rules.bestMatch(sourceBundleID: "other", host: "github.com")?.targetBundleID, "B")
        XCTAssertEqual(rules.bestMatch(sourceBundleID: "com.tinyspeck.slackmacgap", host: "example.com")?.targetBundleID, "A")
        XCTAssertNil(rules.bestMatch(sourceBundleID: "other", host: "example.com"))
    }

    func testEarlierRuleWinsTies() {
        let rules = [rule(domain: "a.com", target: "first"), rule(domain: "a.com", target: "second")]
        XCTAssertEqual(rules.bestMatch(sourceBundleID: nil, host: "a.com")?.targetBundleID, "first")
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

    func testParsesGitHubReleaseJSON() {
        let json = #"{"tag_name":"v1.3.0","html_url":"https://github.com/SanderBreivik/Vega/releases/tag/v1.3.0"}"#
        let info = UpdateCheck.parseRelease(Data(json.utf8))
        XCTAssertEqual(info?.version, "1.3.0")
        XCTAssertEqual(info?.pageURL.lastPathComponent, "v1.3.0")
        XCTAssertNil(UpdateCheck.parseRelease(Data("{}".utf8)))
    }
}
