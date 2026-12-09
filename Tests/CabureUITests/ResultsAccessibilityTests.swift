import AppKit
import XCTest
@testable import CabureCore
@testable import CabureUI

final class ResultsAccessibilityTests: XCTestCase {
    private func store(_ count: Int) -> IndexStore {
        var buffer = ScanBuffer()
        for i in 1...count {
            let name = "item-\(i).txt"
            buffer.ids.append(UInt32(i)); buffer.parents.append(0); buffer.sizes.append(UInt32(i))
            buffer.mtimes.append(1_700_000_000); buffer.btimes.append(1_600_000_000); buffer.flags.append(SiftFlag.userArea)
            buffer.depths.append(3); buffer.kinds.append(3)
            buffer.nameLens.append(UInt32(name.utf8.count)); buffer.nameBytes.append(contentsOf: name.utf8)
        }
        let store = IndexStore(scan: ScanOutput(buffers: [buffer], count: count + 1, homeIndex: 0, elapsed: 0, finishedAt: 0),
                               config: IndexConfig(rootPath: "/"))
        store.write { store.buildHash() }
        return store
    }

    /// Accessibility clients such as VoiceOver read the results table's children on the main thread.
    @available(macOS, deprecated: 10.10)
    func testAccessibilityReadsOnlyTheRowsOnScreen() throws {
        _ = NSApplication.shared
        let controller = SearchViewController(snapshot: true)
        controller.view.frame = NSRect(origin: .zero, size: Theme.panelSize)
        let found = try XCTUnwrap(Searcher.search(.parse("item"), options: .init(sort: .name, ascending: true), in: store(100_000)))
        XCTAssertEqual(found.total, 100_000)
        controller.present(found)
        controller.view.layoutSubtreeIfNeeded()
        let table = try XCTUnwrap(controller.results.subviews.compactMap { ($0 as? NSScrollView)?.documentView as? NSTableView }.first)
        XCTAssertEqual(table.numberOfRows, 100_000)

        // The elements are AppKit's private row objects, so only their number is read.
        let began = CFAbsoluteTimeGetCurrent()
        let children = (table.accessibilityAttributeValue(.children) as? NSArray)?.count ?? 0
        let rows = (table.accessibilityAttributeValue(.rows) as? NSArray)?.count ?? 0
        let elapsed = CFAbsoluteTimeGetCurrent() - began

        XCTAssertGreaterThan(rows, 0, "the rows on screen stay readable")
        XCTAssertLessThan(rows, 100)
        XCTAssertLessThan(children, 100)
        XCTAssertLessThan(elapsed, 0.2)
    }
}
