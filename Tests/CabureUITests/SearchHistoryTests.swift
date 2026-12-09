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

    func testSavedMenuListsRecentSearchesAndHidesThoseAlreadyFavorited() throws {
        _ = NSApplication.shared
        let (preferences, cleanup) = try defaults(); defer { cleanup() }
        for index in 0..<12 { SearchHistory.record(search("q\(index)"), in: preferences) }
        var favorite = search("q11")
        favorite.name = "Favorite"
        QuickFilter.save([favorite], to: preferences)
        let controller = SearchViewController(snapshot: true, preferences: preferences)
        _ = controller.view
        let menu = try XCTUnwrap(controller.filters.savedMenu?())
        let header = try XCTUnwrap(menu.items.firstIndex { $0.title == L10n.text("history.title") })
        let inline = menu.items[(header + 1)...].prefix { $0.submenu == nil && !$0.isSeparatorItem }.map(\.title)
        XCTAssertEqual(inline, (1...10).reversed().map { "q\($0)" })
        func submenu(_ key: String) throws -> NSMenu { try XCTUnwrap(menu.items.first { $0.title == L10n.text(key) }?.submenu) }
        XCTAssertEqual(try submenu("history.more").items.map(\.title), ["q0"])
        XCTAssertEqual(try submenu("history.saveFavorite").items.count, 11)

        let restore = try XCTUnwrap(menu.items.first { $0.title == "q5" })
        NSApp.sendAction(try XCTUnwrap(restore.action), to: restore.target, from: restore)
        XCTAssertEqual(controller.searchField.text, "q5")

        let forget = try XCTUnwrap(try submenu("history.remove").items.first { $0.title == "q5" })
        NSApp.sendAction(try XCTUnwrap(forget.action), to: forget.target, from: forget)
        XCTAssertFalse(SearchHistory.load(from: preferences).contains { $0.query == "q5" })

        let save = try XCTUnwrap(menu.items.first { $0.title == L10n.text("quickFilter.save") })
        XCTAssertEqual(save.keyEquivalent, "s")
        XCTAssertEqual(save.keyEquivalentModifierMask, .command)
    }

    func testClearingHistoryForgetsEverySearch() throws {
        let (preferences, cleanup) = try defaults(); defer { cleanup() }
        SearchHistory.record(search("invoice"), in: preferences)
        SearchHistory.clear(in: preferences)
        XCTAssertTrue(SearchHistory.load(from: preferences).isEmpty)
        XCTAssertNil(preferences.data(forKey: SearchHistory.storageKey))
    }

    func testDefaultPanelShortcutsAreAllDistinct() {
        XCTAssertEqual(Set(StashShortcut.allCases.map(\.defaultChord)).count, StashShortcut.allCases.count)
    }

    func testFiltersSavedBeforeTheModeFieldStillDecode() throws {
        let legacy = #"[{"name":"Old","query":"invoice","hiddenOnly":false}]"#
        let filters = try JSONDecoder().decode([QuickFilter].self, from: Data(legacy.utf8))
        XCTAssertNil(filters.first?.additionalOnly)
    }
}
