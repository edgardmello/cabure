import AppKit
import Quartz
import XCTest
import CabureCore
@testable import CabureUI

/// Focus around the Quick Look panel. scripts/focus-probe.swift checks the same thing with real input.
final class PreviewFocusTests: XCTestCase {
    private var root: URL!
    private var panel: SearchPanel!

    override func setUpWithError() throws {
        _ = NSApplication.shared
        root = FileManager.default.temporaryDirectory.appendingPathComponent("PreviewFocus-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        for index in 0..<5 { try Data().write(to: root.appendingPathComponent("row\(index).txt")) }
        let config = IndexConfig(rootPath: root.path)
        let store = IndexStore(scan: try XCTUnwrap(Scanner(config: config, threads: 1).run()), config: config)
        panel = SearchPanel(snapshot: true)
        try panel.searchController.prepareSnapshot(state: "results", query: "row", options: .init(sort: .name, ascending: true),
                                                   store: store, selection: 0)
        panel.makeKeyAndOrderFront(nil)
    }

    override func tearDownWithError() throws {
        panel.searchController.quickLook.close()
        QLPreviewPanel.shared().close()
        panel.close()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        QLPreviewPanel.shared().orderOut(nil)
        try? FileManager.default.removeItem(at: root)
    }

    private func key(_ code: UInt16, _ characters: String) -> NSEvent {
        NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: panel.windowNumber,
                         context: nil, characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code)!
    }

    /// Clicking the preview makes it the key window. Keys must come back to the search panel, or they reach
    /// whichever app is underneath.
    func testSearchPanelGetsKeysBackAfterThePreviewBecomesKeyAndCloses() throws {
        let controller = panel.searchController
        XCTAssertTrue(controller.handleKey(key(125, "")))
        XCTAssertTrue(controller.handleKey(key(49, " ")))
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        XCTAssertTrue(controller.quickLook.isVisible)

        QLPreviewPanel.shared().makeKeyAndOrderFront(nil)
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        XCTAssertTrue(panel.isKeyWindow, "the search panel takes keys back while the preview stays open")

        XCTAssertTrue(controller.quickLook.previewPanel(nil, handle: key(49, " ")))
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))
        XCTAssertFalse(controller.quickLook.isVisible)
        XCTAssertTrue(panel.isKeyWindow)
        XCTAssertTrue(panel.firstResponder === controller.results)
    }
}
