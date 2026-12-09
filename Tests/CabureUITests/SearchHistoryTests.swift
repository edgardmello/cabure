import AppKit
import XCTest
import CabureCore
@testable import CabureUI

final class SearchHistoryTests: XCTestCase {
    private func defaults() throws -> (UserDefaults, () -> Void) {
        let suite = "CabureSearchHistory-" + UUID().uuidString
        let preferences = try XCTUnwrap(UserDefaults(suiteName: suite))
        return (preferences, { preferences.removePersistentDomain(forName: suite) })
    }

    private func search(_ query: String, kind: UInt8? = nil) -> QuickFilter {
        QuickFilter(name: query, query: query, kind: kind, folder: nil, volume: nil, hiddenOnly: false)
    }

    func testRepeatedSearchMovesToTopInsteadOfDuplicating() throws {
        let (preferences, cleanup) = try defaults(); defer { cleanup() }
        for query in ["invoice", "readme", "invoice"] { SearchHistory.record(search(query), in: preferences) }
        XCTAssertEqual(SearchHistory.load(from: preferences).map(\.query), ["invoice", "readme"])
    }

    func testSameTextWithDifferentKindIsADifferentSearch() throws {
        let (preferences, cleanup) = try defaults(); defer { cleanup() }
        SearchHistory.record(search("report"), in: preferences)
        SearchHistory.record(search("report", kind: Query.kindValue("doc")), in: preferences)
        XCTAssertEqual(SearchHistory.load(from: preferences).count, 2)
    }

    func testHistoryKeepsOnlyTheNewestEntriesUpToTheLimit() throws {
        let (preferences, cleanup) = try defaults(); defer { cleanup() }
        for index in 0..<(SearchHistory.limit + 5) { SearchHistory.record(search("query \(index)"), in: preferences) }
        let entries = SearchHistory.load(from: preferences)
        XCTAssertEqual(entries.count, SearchHistory.limit)
        XCTAssertEqual(entries.first?.query, "query \(SearchHistory.limit + 4)")
        XCTAssertEqual(entries.last?.query, "query 5")
    }

    func testBlankQueriesAndDisabledHistoryRecordNothing() throws {
        let (preferences, cleanup) = try defaults(); defer { cleanup() }
        SearchHistory.record(search("   "), in: preferences)
        XCTAssertTrue(SearchHistory.load(from: preferences).isEmpty)
        preferences.set(false, forKey: SearchHistory.enabledKey)
        SearchHistory.record(search("invoice"), in: preferences)
        XCTAssertTrue(SearchHistory.load(from: preferences).isEmpty)
    }

    func testControllerRemembersTheWholeSearchState() throws {
        _ = NSApplication.shared
        let (preferences, cleanup) = try defaults(); defer { cleanup() }
        let controller = SearchViewController(snapshot: true, preferences: preferences)
        _ = controller.view
        controller.searchField.text = "  annual invoice "
        controller.filters.select(Int(try XCTUnwrap(Query.kindValue("doc"))), notify: false)
        controller.rememberSearch()
        let entry = try XCTUnwrap(SearchHistory.load(from: preferences).first)
        XCTAssertEqual(entry.name, "annual invoice")
        XCTAssertEqual(entry.query, "  annual invoice ")
        XCTAssertEqual(entry.kind, Query.kindValue("doc"))
        XCTAssertNil(entry.additionalOnly)
        XCTAssertTrue(entry.sameSearch(as: controller.currentSearch(named: "Saved under another name")))
    }

    func testTopicsSearchFallsBackToAllWhenTopicsAreUnavailable() throws {
        _ = NSApplication.shared
        let (preferences, cleanup) = try defaults(); defer { cleanup() }
        var saved = search("claude session")
        saved.additionalOnly = true
        QuickFilter.save([saved], to: preferences)
        let controller = SearchViewController(snapshot: true, preferences: preferences)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: Theme.panelSize), styleMask: .borderless,
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentViewController = controller
        defer { window.close() }
        let key = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.control, .option], timestamp: 0,
                                   windowNumber: window.windowNumber, context: nil, characters: "1",
                                   charactersIgnoringModifiers: "1", isARepeat: false, keyCode: 18)!
        XCTAssertTrue(controller.handleKey(key))
        XCTAssertEqual(controller.searchField.text, "claude session")
        XCTAssertFalse(controller.filters.additionalSelected)
        XCTAssertNil(controller.filters.options.kind)
    }

    func testFiltersSavedBeforeTheModeFieldStillDecode() throws {
        let legacy = #"[{"name":"Old","query":"invoice","hiddenOnly":false}]"#
        let filters = try JSONDecoder().decode([QuickFilter].self, from: Data(legacy.utf8))
        XCTAssertNil(filters.first?.additionalOnly)
    }
}
