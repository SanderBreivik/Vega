import XCTest
@testable import VegaCore

final class ProfilesTests: XCTestCase {
    func testChromiumProfilesAreParsedAndSortedByName() {
        let json = """
        {"profile": {"info_cache": {
            "Profile 1": {"name": "Work"},
            "Default": {"name": "Personal"}
        }}}
        """
        let profiles = Profiles.parseChromium(Data(json.utf8))
        XCTAssertEqual(profiles, [Profile(id: "Default", name: "Personal"),
                                  Profile(id: "Profile 1", name: "Work")])
    }

    func testChromiumBlankNameFallsBackToFolder() {
        let json = #"{"profile": {"info_cache": {"Profile 2": {"name": "  "}}}}"#
        XCTAssertEqual(Profiles.parseChromium(Data(json.utf8)), [Profile(id: "Profile 2", name: "Profile 2")])
    }

    func testChromiumInvalidJSONGivesNoProfiles() {
        XCTAssertTrue(Profiles.parseChromium(Data("not json".utf8)).isEmpty)
        XCTAssertTrue(Profiles.parseChromium(Data("{}".utf8)).isEmpty)
    }

    func testFirefoxProfilesIgnoreOtherSections() {
        let ini = """
        [Install4F96D1932A9F858E]
        Default=Profiles/abc.default-release
        [Profile1]
        Name=work
        IsRelative=1
        [Profile0]
        Name=default-release
        [General]
        StartWithLastProfile=1
        """
        XCTAssertEqual(Profiles.parseFirefox(ini).map(\.id), ["work", "default-release"])
    }

    func testFirefoxEmptyNameIsSkipped() {
        XCTAssertTrue(Profiles.parseFirefox("[Profile0]\nName=\n").isEmpty)
    }

    func testChromiumArgumentsUseProfileDirectory() {
        let url = URL(string: "https://example.com/a?b=1")!
        let args = Profiles.arguments(for: "com.google.Chrome", profile: Profile(id: "Profile 1", name: "Work"), urls: [url])
        XCTAssertEqual(args, ["--profile-directory=Profile 1", "https://example.com/a?b=1"])
    }

    func testFirefoxArgumentsOpenEachURLInNewTab() {
        let urls = [URL(string: "https://a.com")!, URL(string: "https://b.com")!]
        let args = Profiles.arguments(for: "org.mozilla.firefox", profile: Profile(id: "work", name: "work"), urls: urls)
        XCTAssertEqual(args, ["-P", "work", "-new-tab", "https://a.com", "-new-tab", "https://b.com"])
    }

    func testUnsupportedBrowsersHaveNoProfileSupport() {
        XCTAssertNil(Profiles.kind(for: "com.apple.Safari"))
        XCTAssertNil(Profiles.kind(for: "company.thebrowser.Browser")) // Arc: no profile support
        XCTAssertNil(Profiles.arguments(for: "com.apple.Safari", profile: Profile(id: "x", name: "x"), urls: []))
    }
}
