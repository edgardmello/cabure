import AppKit
import XCTest
@testable import CabureUI

final class NaturalSearchUITests: XCTestCase {
    func testShortcutAndRestore() throws {
        _ = NSApplication.shared
        let panel = SearchPanel(snapshot: true)
        let controller = panel.searchController
        controller.searchField.text = "catalago lightroom"
        let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.command, .shift],
            timestamp: 0, windowNumber: panel.windowNumber, context: nil, characters: "\r",
            charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36))
        XCTAssertTrue(controller.handleKey(event))
        XCTAssertEqual(controller.searchField.text, "ext:lrcat")
        controller.interpretSearch()
        XCTAssertEqual(controller.searchField.text, "catalago lightroom")
    }

    func testModelValidation() {
        XCTAssertEqual(LocalSearchModel.validated(["contains:kind:video", "orientation:portrait"]),
                       "contains:kind:video orientation:portrait")
        for bad in ["in:/tmp", "kind:nonsense", "ext:jpg | name:test", "ratio:0:1", "contains:size:<1mb", "content:abc"] {
            XCTAssertNil(LocalSearchModel.validated([bad]), bad)
        }
    }

    func testLocalServer() async throws {
        let provider = ProcessInfo.processInfo.environment["CABURE_TEST_PROVIDER"]
        try XCTSkipUnless(provider != nil)
        let suite = "CabureModel-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(provider, forKey: "naturalProvider")
        defaults.set(ProcessInfo.processInfo.environment["CABURE_TEST_MODEL"], forKey: "naturalStudio")
        let result = try await LocalSearchModel(defaults).suggest("songs")
        XCTAssertEqual(result, "kind:audio")
    }
}
