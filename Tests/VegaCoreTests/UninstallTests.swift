import Foundation
import XCTest
@testable import VegaCore

final class UninstallTests: XCTestCase {
    func testHomebrewRequiresExplicitOptInToZap() {
        XCTAssertEqual(Uninstall.command(deleteData: false), "brew uninstall --cask SanderBreivik/vega/vega")
        XCTAssertEqual(Uninstall.command(deleteData: true), "brew uninstall --cask --zap SanderBreivik/vega/vega")
    }

    func testDetectsOnlyTheManagedCopy() throws {
        let files = FileManager.default
        let root = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? files.removeItem(at: root) }
        let app = root.appendingPathComponent("Custom Applications/Vega.app")
        let preview = root.appendingPathComponent("Test/Vega.app")
        let prefix = root.appendingPathComponent("homebrew")
        let version = prefix.appendingPathComponent("Caskroom/vega/1.3.1")
        let roots = [root.appendingPathComponent("missing").path, prefix.path]
        for url in [app, preview] { try files.createDirectory(at: url, withIntermediateDirectories: true) }
        XCTAssertEqual(Uninstall.installation(of: app, prefixes: roots), .standalone)
        try files.createDirectory(at: version, withIntermediateDirectories: true)
        XCTAssertEqual(Uninstall.installation(of: app, prefixes: roots), .uncertain)
        try files.createSymbolicLink(at: version.appendingPathComponent("Vega.app"), withDestinationURL: app)
        XCTAssertEqual(Uninstall.installation(of: app, prefixes: roots), .uncertain)
        let receipt = prefix.appendingPathComponent("Caskroom/vega/.metadata/INSTALL_RECEIPT.json")
        try files.createDirectory(at: receipt.deletingLastPathComponent(), withIntermediateDirectories: true)
        let brew = prefix.appendingPathComponent("bin/brew")
        try files.createDirectory(at: brew.deletingLastPathComponent(), withIntermediateDirectories: true)
        let stub = """
        #!/bin/sh
        test "$*" = "uninstall --cask --zap SanderBreivik/vega/vega" || exit 2
        test "$HOMEBREW_NO_AUTOREMOVE" = "1" || exit 3
        """
        try stub.write(to: brew, atomically: true, encoding: .utf8)
        try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: brew.path)
        try Data(#"{"source":{"tap":"other/vega"}}"#.utf8).write(to: receipt)
        XCTAssertEqual(Uninstall.installation(of: app, prefixes: roots), .uncertain)
        try Data(#"{"source":{"tap":"sanderbreivik/vega"}}"#.utf8).write(to: receipt)
        XCTAssertEqual(Uninstall.installation(of: app, prefixes: roots), .homebrew(brew))
        let process = Uninstall.process(brew: brew, deleteData: true)
        try process.run()
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0)
        XCTAssertEqual(Uninstall.installation(of: preview, prefixes: roots), .separateCopy)
        try files.removeItem(at: app)
        XCTAssertEqual(Uninstall.installation(of: preview, prefixes: roots), .uncertain)
    }

    func testCleanupOnlyRemovesVegaCaches() throws {
        let files = FileManager.default
        let library = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? files.removeItem(at: library) }
        let removed = ["Caches/app.vega.Vega", "HTTPStorages/app.vega.Vega"]
        let kept = ["Caches/app.vega.Vega.other", "Application Support/Google/Chrome", "HTTPStorages/other"]
        for path in removed + kept {
            try files.createDirectory(at: library.appendingPathComponent(path), withIntermediateDirectories: true)
        }
        try Uninstall.removeCaches(in: library)
        try Uninstall.removeCaches(in: library)
        for path in removed { XCTAssertFalse(files.fileExists(atPath: library.appendingPathComponent(path).path)) }
        for path in kept { XCTAssertTrue(files.fileExists(atPath: library.appendingPathComponent(path).path)) }
    }
}
