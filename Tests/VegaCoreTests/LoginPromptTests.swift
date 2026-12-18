import Foundation
import XCTest
@testable import VegaCore

final class LoginPromptTests: XCTestCase {
    private func withPrompt(_ test: (LoginPrompt) -> Void) {
        let suite = "VegaTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        test(LoginPrompt(defaults: defaults))
    }

    func testOnlyAsksOnce() {
        withPrompt { prompt in
            XCTAssertTrue(prompt.shouldAsk(firstLaunch: true, directLaunch: true, unregistered: true))
            XCTAssertFalse(prompt.shouldAsk(firstLaunch: false, directLaunch: true, unregistered: true))
        }
    }

    func testDefersUntilDirectLaunch() {
        withPrompt { prompt in
            XCTAssertFalse(prompt.shouldAsk(firstLaunch: true, directLaunch: false, unregistered: true))
            XCTAssertFalse(prompt.shouldAsk(firstLaunch: false, directLaunch: false, unregistered: true))
            XCTAssertTrue(prompt.shouldAsk(firstLaunch: false, directLaunch: true, unregistered: true))
        }
    }

    func testRespectsExistingChoices() {
        withPrompt { prompt in
            XCTAssertFalse(prompt.shouldAsk(firstLaunch: false, directLaunch: true, unregistered: true))
        }
        withPrompt { prompt in
            XCTAssertFalse(prompt.shouldAsk(firstLaunch: true, directLaunch: true, unregistered: false))
            XCTAssertFalse(prompt.shouldAsk(firstLaunch: false, directLaunch: true, unregistered: true))
        }
        withPrompt { prompt in
            XCTAssertFalse(prompt.shouldAsk(firstLaunch: true, directLaunch: false, unregistered: true))
            prompt.dismiss()
            XCTAssertFalse(prompt.shouldAsk(firstLaunch: false, directLaunch: true, unregistered: true))
        }
    }
}
