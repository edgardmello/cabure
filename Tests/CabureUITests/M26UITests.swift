import AppKit
import Carbon
import Quartz
import XCTest
import CabureCore
@testable import CabureUI

final class M26UITests: XCTestCase {
    private func fixture() throws -> (URL, IndexStore, IndexConfig) {
        _ = NSApplication.shared
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("CabureM26-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        for index in 0..<100 { try Data().write(to: root.appendingPathComponent(String(format: "row%03d.txt", index))) }
        let config = IndexConfig(rootPath: root.path)
        let store = IndexStore(scan: try XCTUnwrap(Scanner(config: config, threads: 1).run()), config: config)
        return (root, store, config)
    }
    func testPresentationWithoutResetKeepsPixelOffset() throws {
        let (root, store, _) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let controller = SearchViewController(snapshot: true)
        controller.view.frame = NSRect(origin: .zero, size: Theme.panelSize)
        let found = try XCTUnwrap(Searcher.search(.parse("row"), options: .init(sort: .name, ascending: true), in: store))
        controller.present(found)
        controller.view.layoutSubtreeIfNeeded()
        let scroll = try XCTUnwrap(controller.results.subviews.compactMap { $0 as? NSScrollView }.first)
        scroll.contentView.scroll(to: NSPoint(x: 0, y: 1234.5))
        let origin = scroll.contentView.bounds.origin
        let selected = controller.results.selectedID
        controller.present(found, resetScroll: false)
        XCTAssertEqual(scroll.contentView.bounds.origin, origin)
        XCTAssertEqual(controller.results.selectedID, selected)
    }
}

extension M26UITests {
    private func key(_ code: UInt16, characters: String = "", flags: NSEvent.ModifierFlags = [],
                     time: TimeInterval = 0, repeatKey: Bool = false, windowNumber: Int = 0) -> NSEvent {
        NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: time, windowNumber: windowNumber, context: nil,
                        characters: characters, charactersIgnoringModifiers: characters, isARepeat: repeatKey, keyCode: code)!
    }
    func testRefreshKeepsPixelsIdentityAndNeighborDuringScrolling() throws {
        let (root, store, config) = try fixture(); defer { try? FileManager.default.removeItem(at: root) }
        let view = ResultsView(frame: NSRect(x: 0, y: 0, width: 760, height: 450))
        let query = Query.parse("row"), options = SearchOptions(sort: .name, ascending: true)
        let base = SearchPresentation(try XCTUnwrap(Searcher.search(query, options: options, in: store)))
        view.show(base, selection: 2); view.layoutSubtreeIfNeeded()
        let scroll = try XCTUnwrap(view.subviews.compactMap { $0 as? NSScrollView }.first)
        scroll.contentView.scroll(to: NSPoint(x: 0, y: 1234.5))
        let origin = scroll.contentView.bounds.origin, selected = try XCTUnwrap(view.selectedItem)
        NotificationCenter.default.post(name: NSScrollView.willStartLiveScrollNotification, object: scroll)
        try Data().write(to: root.appendingPathComponent("row000-new.txt"))
        _ = IndexUpdater(config: config).apply([FSChange(path: root.appendingPathComponent("row000-new.txt").path)], to: store)
        let updated = SearchPresentation(try XCTUnwrap(Searcher.search(query, options: options, in: store)))
        view.refresh(updated)
        XCTAssertTrue(view.result === base)
        XCTAssertEqual(scroll.contentView.bounds.origin, origin)
        NotificationCenter.default.post(name: NSScrollView.didEndLiveScrollNotification, object: scroll)
        XCTAssertEqual(view.selectedItem?.path, selected.path)
        XCTAssertEqual(scroll.contentView.bounds.origin, origin)
        let row = view.selectedRow
        try FileManager.default.removeItem(atPath: selected.path)
        _ = IndexUpdater(config: config).apply([FSChange(path: selected.path)], to: store)
        view.refresh(try XCTUnwrap(Searcher.search(query, options: options, in: store)))
        XCTAssertEqual(view.selectedRow, row)
        XCTAssertNotEqual(view.selectedItem?.path, selected.path)
        XCTAssertEqual(scroll.contentView.bounds.origin, origin)
        let identity = view.selectedID
        let supplemented = try XCTUnwrap(view.result).supplement([.init(sourceID: "startup", entryID: 90, detail: "Late matching detail")], options: options)
        view.refresh(supplemented)
        XCTAssertEqual(view.selectedID, identity)
        XCTAssertEqual(scroll.contentView.bounds.origin, origin)
        let source = SearchSource(id: "startup", displayName: "Disk", isOnline: false, store: store)
        view.refresh(SearchPresentation(try XCTUnwrap(MultiSearcher.search(query, options: options, in: [source]))))
        XCTAssertEqual(view.selectedID, identity)
        XCTAssertEqual(scroll.contentView.bounds.origin, origin)
        view.select(0)
        XCTAssertLessThan(scroll.contentView.bounds.origin.y, origin.y)
        view.select(99)
        XCTAssertGreaterThan(scroll.contentView.bounds.origin.y, origin.y)
    }
    func testSpaceInputBrowsingMarkedTextAndDisabledPreference() throws {
        let (root, store, _) = try fixture(); defer { try? FileManager.default.removeItem(at: root) }
        let suite = "CabureM26UI-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite)); defer { defaults.removePersistentDomain(forName: suite) }
        let controller = SearchViewController(snapshot: true, preferences: defaults)
        try controller.prepareSnapshot(state: "results", query: "row", options: .init(), store: store, selection: 0)
        let space = key(49, characters: " ")
        XCTAssertFalse(controller.browsingResults)
        XCTAssertFalse(controller.handleKey(space))
        XCTAssertEqual(controller.footer.previewKey, "⌘Y")
        for code: UInt16 in [126, 125, 116, 121, 115, 119] {
            XCTAssertTrue(controller.handleKey(key(code)))
            XCTAssertTrue(controller.browsingResults)
            XCTAssertEqual(controller.footer.previewKey, L10n.text("hint.space"))
            controller.searchField.onChange?()
            XCTAssertFalse(controller.browsingResults)
            XCTAssertFalse(controller.handleKey(space))
        }
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: Theme.panelSize), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentViewController = controller; window.delegate = controller
        defer { window.close() }
        controller.searchField.focus()
        let editor = try XCTUnwrap(controller.searchField.input.currentEditor() as? SearchEditor)
        editor.setSelectedRange(NSRange(location: editor.string.utf16.count, length: 0))
        editor.keyDown(with: space)
        XCTAssertEqual(controller.searchField.text, "row ")
        XCTAssertFalse(controller.browsingResults)
        controller.results.onPointerSelection?()
        XCTAssertTrue(controller.browsingResults)
        controller.searchField.editor.setMarkedText("拼", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        XCTAssertTrue(controller.searchField.editor.hasMarkedText())
        XCTAssertFalse(controller.handleKey(space))
        controller.searchField.editor.unmarkText()
        defaults.set(false, forKey: "previewWithSpace")
        controller.results.onPointerSelection?()
        XCTAssertFalse(controller.handleKey(space))
        editor.setSelectedRange(NSRange(location: editor.string.utf16.count, length: 0))
        editor.keyDown(with: space)
        XCTAssertTrue(controller.searchField.text.hasSuffix(" "))
        controller.panelWillShow()
        XCTAssertFalse(controller.browsingResults)
        XCTAssertEqual(controller.footer.previewKey, "⌘Y")
    }
    func testQuickLookToggleNavigationAndEscapeKeepPanel() throws {
        let (root, store, _) = try fixture(); defer { try? FileManager.default.removeItem(at: root) }
        let panel = SearchPanel(snapshot: true)
        defer { panel.searchController.quickLook.close(); panel.close() }
        let controller = panel.searchController
        try controller.prepareSnapshot(state: "results", query: "row", options: .init(sort: .name, ascending: true), store: store, selection: 0)
        panel.makeKeyAndOrderFront(nil)
        let space = key(49, characters: " ")
        XCTAssertTrue(controller.handleKey(key(125)))
        XCTAssertTrue(controller.handleKey(space))
        XCTAssertTrue(controller.quickLook.isVisible)
        XCTAssertTrue(panel.isKeyWindow, "the preview never takes the keyboard")
        XCTAssertTrue(panel.firstResponder === controller.results)
        XCTAssertEqual(controller.quickLook.shownURL?.path, controller.results.selectedItem?.path)
        let previous = controller.results.selectedID
        XCTAssertTrue(controller.handleKey(key(125)))
        XCTAssertNotEqual(controller.results.selectedID, previous)
        XCTAssertEqual(controller.quickLook.shownURL?.path, controller.results.selectedItem?.path, "the preview follows the selection")
        XCTAssertTrue(controller.handleKey(space))
        XCTAssertFalse(controller.quickLook.isVisible)
        XCTAssertTrue(panel.firstResponder === controller.results)
        XCTAssertTrue(controller.handleKey(space))
        XCTAssertTrue(controller.handleKey(key(53)))
        XCTAssertFalse(controller.quickLook.isVisible)
        XCTAssertTrue(panel.isVisible)
        let commandY = key(16, characters: "y", flags: .command)
        XCTAssertTrue(controller.handleKey(commandY))
        XCTAssertTrue(controller.quickLook.isVisible)
        XCTAssertTrue(panel.isKeyWindow)
        XCTAssertTrue(controller.handleKey(commandY))
        XCTAssertFalse(controller.quickLook.isVisible)
        XCTAssertTrue(panel.firstResponder === controller.results)
    }
    func testQuickLookReturnsToResultsAndRestoresCaretOnTyping() throws {
        let (root, store, _) = try fixture(); defer { try? FileManager.default.removeItem(at: root) }
        let panel = SearchPanel(snapshot: true)
        defer { panel.searchController.quickLook.close(); panel.close() }
        let controller = panel.searchController
        try controller.prepareSnapshot(state: "results", query: "row", options: .init(sort: .name, ascending: true), store: store, selection: 0)
        panel.makeKeyAndOrderFront(nil)
        controller.quickLook.close()
        controller.searchField.focus()
        controller.searchField.editor.selectedRange = NSRange(location: 1, length: 0)
        XCTAssertFalse(controller.browsingResults)
        let commandY = key(16, characters: "y", flags: .command)
        XCTAssertTrue(controller.searchField.editor.performKeyEquivalent(with: commandY))
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        XCTAssertTrue(controller.quickLook.isVisible)
        XCTAssertTrue(panel.firstResponder === controller.results)
        XCTAssertTrue(controller.browsingResults)
        let held = key(16, characters: "y", flags: .command, repeatKey: true)
        XCTAssertTrue(controller.handleKey(held))
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        XCTAssertTrue(controller.quickLook.isVisible)
        XCTAssertTrue(controller.handleKey(key(49, characters: " ")))
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        XCTAssertFalse(controller.quickLook.isVisible)
        XCTAssertTrue(panel.isVisible)
        XCTAssertTrue(panel.firstResponder === controller.results)
        XCTAssertTrue(controller.browsingResults)
        XCTAssertEqual(controller.searchField.text, "row")

        panel.keyDown(with: key(7, characters: "x"))
        XCTAssertTrue(panel.firstResponder === controller.searchField.editor)
        XCTAssertFalse(controller.browsingResults)
        XCTAssertEqual(controller.searchField.text, "rxow")
        XCTAssertEqual(controller.searchField.editor.selectedRange, NSRange(location: 2, length: 0))
        controller.searchField.editor.keyDown(with: key(49, characters: " "))
        XCTAssertEqual(controller.searchField.text, "rx ow")
    }

    func testQuickLookWindowClosePreservesSelectionAndEscapeSequence() throws {
        let (root, store, _) = try fixture(); defer { try? FileManager.default.removeItem(at: root) }
        let panel = SearchPanel(snapshot: true)
        let controller = panel.searchController
        defer {
            controller.quickLook.close()
            panel.close()
            RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        }
        var hides = 0
        controller.hidePanel = { hides += 1 }
        try controller.prepareSnapshot(state: "results", query: "row", options: .init(), store: store, selection: 0)
        panel.makeKeyAndOrderFront(nil)
        controller.searchField.focus()
        controller.searchField.editor.selectedRange = NSRange(location: 1, length: 1)
        let commandY = key(16, characters: "y", flags: .command)
        XCTAssertTrue(controller.handleKey(commandY))
        let preview = try XCTUnwrap(NSApp.windows.first { $0.isVisible && $0.contentView is QLPreviewView })
        let closeButton = try XCTUnwrap(preview.standardWindowButton(.closeButton))
        let selected = controller.results.selectedID
        closeButton.performClick(nil)
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        XCTAssertFalse(controller.quickLook.isVisible)
        XCTAssertEqual(controller.results.selectedID, selected)
        XCTAssertTrue(panel.firstResponder === controller.results)
        XCTAssertTrue(controller.handleKey(key(53, time: 1)))
        XCTAssertEqual(hides, 0)
        panel.keyDown(with: key(14, characters: "é"))
        XCTAssertEqual(controller.searchField.text, "réw")
        XCTAssertEqual(controller.searchField.editor.selectedRange, NSRange(location: 2, length: 0))

        try controller.prepareSnapshot(state: "results", query: "row", options: .init(), store: store, selection: 0)
        XCTAssertTrue(controller.handleKey(commandY))
        XCTAssertTrue(controller.quickLook.isVisible)
        NSApp.sendEvent(key(53, time: 2, windowNumber: preview.windowNumber))
        XCTAssertFalse(controller.quickLook.isVisible)
        XCTAssertEqual(hides, 0)
        XCTAssertTrue(controller.handleKey(key(53, time: 2 + NSEvent.doubleClickInterval / 4, repeatKey: true)))
        XCTAssertEqual(hides, 0)
        XCTAssertTrue(controller.handleKey(key(53, time: 2 + NSEvent.doubleClickInterval / 2)))
        XCTAssertEqual(hides, 1)
    }

    func testTabSwitchesFocusAndCommandLEditsTheWholeQuery() throws {
        let (root, store, _) = try fixture(); defer { try? FileManager.default.removeItem(at: root) }
        let panel = SearchPanel(snapshot: true)
        defer { panel.searchController.quickLook.close(); panel.close() }
        let controller = panel.searchController
        try controller.prepareSnapshot(state: "results", query: "row", options: .init(sort: .name, ascending: true), store: store, selection: 0)
        panel.makeKeyAndOrderFront(nil)
        controller.searchField.focus()
        controller.searchField.editor.selectedRange = NSRange(location: 1, length: 0)
        let tab = key(48, characters: "\t"), backTab = key(48, characters: "\u{19}", flags: .shift)
        let commandY = key(16, characters: "y", flags: .command), commandL = key(37, characters: "l", flags: .command)

        XCTAssertTrue(controller.handleKey(tab))
        XCTAssertTrue(panel.firstResponder === controller.results)
        XCTAssertTrue(controller.browsingResults)
        XCTAssertTrue(controller.handleKey(commandY))
        XCTAssertTrue(controller.quickLook.isVisible)

        XCTAssertTrue(controller.handleKey(backTab))
        XCTAssertTrue(panel.firstResponder === controller.searchField.editor)
        XCTAssertEqual(controller.searchField.editor.selectedRange, NSRange(location: 1, length: 0), "Tab gives the field its caret back")
        XCTAssertFalse(controller.quickLook.isVisible, "going back to the field closes the floating preview")
        XCTAssertFalse(controller.browsingResults)

        XCTAssertTrue(controller.handleKey(tab))
        XCTAssertTrue(controller.handleKey(commandL))
        XCTAssertTrue(panel.firstResponder === controller.searchField.editor)
        XCTAssertEqual(controller.searchField.editor.selectedRange, NSRange(location: 0, length: 3), "⌘L selects the whole query")
        XCTAssertEqual(controller.searchField.text, "row")
    }

    func testTypingInTheResultsWithThePreviewOpenGoesBackToTheField() throws {
        let (root, store, _) = try fixture(); defer { try? FileManager.default.removeItem(at: root) }
        let panel = SearchPanel(snapshot: true)
        defer { panel.searchController.quickLook.close(); panel.close() }
        let controller = panel.searchController
        try controller.prepareSnapshot(state: "results", query: "row", options: .init(sort: .name, ascending: true), store: store, selection: 0)
        panel.makeKeyAndOrderFront(nil)
        // Which view starts focused depends on the system's keyboard navigation setting, so place the caret explicitly.
        controller.searchField.focus()
        controller.searchField.editor.selectedRange = NSRange(location: 3, length: 0)
        XCTAssertTrue(controller.handleKey(key(48, characters: "\t")))
        XCTAssertTrue(controller.handleKey(key(16, characters: "y", flags: .command)))
        XCTAssertTrue(controller.quickLook.isVisible)
        // Through the window's event routing, as a real keystroke arrives, not straight into keyDown.
        panel.sendEvent(key(7, characters: "x", windowNumber: panel.windowNumber))
        XCTAssertFalse(controller.quickLook.isVisible)
        XCTAssertTrue(panel.firstResponder === controller.searchField.editor)
        XCTAssertEqual(controller.searchField.text, "rowx")
    }

    func testFocusingTheFieldAnyWayClosesTheFloatingPreview() throws {
        let (root, store, _) = try fixture(); defer { try? FileManager.default.removeItem(at: root) }
        let panel = SearchPanel(snapshot: true)
        defer { panel.searchController.quickLook.close(); panel.close() }
        let controller = panel.searchController
        try controller.prepareSnapshot(state: "results", query: "row", options: .init(sort: .name, ascending: true), store: store, selection: 0)
        panel.makeKeyAndOrderFront(nil)
        XCTAssertTrue(controller.handleKey(key(48, characters: "\t")))
        XCTAssertTrue(controller.handleKey(key(16, characters: "y", flags: .command)))
        XCTAssertTrue(controller.quickLook.isVisible)
        // What a click in the field does: it becomes first responder without any shortcut.
        controller.searchField.focus()
        XCTAssertFalse(controller.quickLook.isVisible)
        controller.searchField.editor.selectedRange = NSRange(location: 3, length: 0)
        controller.searchField.editor.keyDown(with: key(49, characters: " "))
        XCTAssertEqual(controller.searchField.text, "row ", "Space types a space once the preview is gone")
    }

    func testTypeFiltersMovedOffTab() {
        XCTAssertEqual(StashShortcut.switchFocus.defaultChord, .init(keyCode: UInt32(kVK_Tab), modifiers: 0))
        XCTAssertEqual(StashShortcut.nextFilter.defaultChord, .init(keyCode: UInt32(kVK_ANSI_RightBracket), modifiers: UInt32(cmdKey)))
        XCTAssertEqual(StashShortcut.previousFilter.defaultChord, .init(keyCode: UInt32(kVK_ANSI_LeftBracket), modifiers: UInt32(cmdKey)))
        let defaults = StashShortcut.allCases.map(\.defaultChord)
        XCTAssertEqual(Set(defaults).count, defaults.count, "no two actions share a default shortcut")
    }

    func testPreviewsNeverTakeTheKeyboard() throws {
        let panel = SearchPanel(snapshot: true)
        defer { panel.close() }
        let preview = try XCTUnwrap(QLPreviewView(frame: .zero, style: .normal))
        let inner = NSView()
        preview.addSubview(inner)
        panel.contentView?.addSubview(preview)
        XCTAssertFalse(panel.makeFirstResponder(preview))
        XCTAssertFalse(panel.makeFirstResponder(inner))
        XCTAssertTrue(panel.makeFirstResponder(panel.searchController.results))
    }

    func testEscapeRequiresTwoDistinctConsecutiveTapsWithinInterval() throws {
        let suite = "CabureM26UI-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        StashShortcut.close.save(.init(keyCode: 2, modifiers: HotKey.carbonModifiers([.command, .shift])), in: defaults)
        let controller = SearchViewController(snapshot: true, preferences: defaults)
        _ = controller.view
        var hides = 0
        controller.hidePanel = { hides += 1 }
        let half = NSEvent.doubleClickInterval / 2
        XCTAssertTrue(controller.handleKey(key(53, time: 1)))
        XCTAssertTrue(controller.handleKey(key(53, time: 1 + half, repeatKey: true)))
        XCTAssertEqual(hides, 0)
        XCTAssertFalse(controller.handleKey(key(7, characters: "x")))
        XCTAssertTrue(controller.handleKey(key(53, time: 1 + half)))
        XCTAssertEqual(hides, 0)
        let expired = 2 + half + NSEvent.doubleClickInterval
        XCTAssertTrue(controller.handleKey(key(53, time: expired)))
        XCTAssertEqual(hides, 0)
        XCTAssertTrue(controller.handleKey(key(53, time: expired + half)))
        XCTAssertEqual(hides, 1)
        XCTAssertFalse(controller.handleKey(key(13, characters: "w", flags: .command)))
        XCTAssertTrue(controller.handleKey(key(2, characters: "d", flags: [.command, .shift])))
        XCTAssertEqual(hides, 2)
    }
    func testExcludedTypesCommitNormalizationUndoRedoAndBlur() throws {
        _ = NSApplication.shared
        let suite = "CabureM26Settings-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite)); defer { defaults.removePersistentDomain(forName: suite) }
        let model = SettingsModel(snapshot: true, preferences: defaults)
        let controller = SettingsWindowController(model: model)
        let window = try XCTUnwrap(controller.window)
        defer { window.close() }
        // A native field uses the same editor and delegate as the grouped settings form.
        let field = ExcludedExtensionsField(model: model)
        window.contentView?.addSubview(field); field.frame = NSRect(x: 0, y: 0, width: 200, height: 24)
        XCTAssertTrue(window.makeFirstResponder(field))
        let editor = try XCTUnwrap(field.currentEditor() as? NSTextView)
        editor.insertText(" .LOG, js , .css log  ", replacementRange: NSRange(location: 0, length: 0))
        XCTAssertNil(defaults.stringArray(forKey: "excludedExtensions"))
        editor.breakUndoCoalescing()
        RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        XCTAssertTrue(field.control(field, textView: editor, doCommandBy: #selector(NSResponder.insertNewline(_:))))
        XCTAssertEqual(field.stringValue, "log js css")
        XCTAssertEqual(defaults.stringArray(forKey: "excludedExtensions"), ["log", "js", "css"])
        RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        XCTAssertTrue(window.performKeyEquivalent(with: key(6, characters: "z", flags: .command)))
        XCTAssertEqual(editor.string, " .LOG, js , .css log  ")
        XCTAssertTrue(window.performKeyEquivalent(with: key(6, characters: "z", flags: [.command, .shift])))
        XCTAssertEqual(editor.string, "log js css")
        editor.insertText(" .INC", replacementRange: NSRange(location: editor.string.utf16.count, length: 0))
        XCTAssertEqual(defaults.stringArray(forKey: "excludedExtensions"), ["log", "js", "css"])
        XCTAssertTrue(window.makeFirstResponder(nil))
        XCTAssertEqual(field.stringValue, "log js css inc")
        XCTAssertEqual(defaults.stringArray(forKey: "excludedExtensions"), ["log", "js", "css", "inc"])
        XCTAssertEqual(L10n.explanation(.fileType("log")), "Its extension (.log) is in Excluded File Types.")
        XCTAssertEqual(L10n.text("coverage.fileType", "3"), "Excluded file types: 3")
    }
}

extension M26UITests {
    func testShrinkingResultsNeverClampPassiveViewport() throws {
        let (root, store, config) = try fixture(); defer { try? FileManager.default.removeItem(at: root) }
        let view = ResultsView(frame: NSRect(x: 0, y: 0, width: 760, height: 450))
        let query = Query.parse("row"), options = SearchOptions(sort: .name, ascending: true)
        view.show(try XCTUnwrap(Searcher.search(query, options: options, in: store)))
        view.layoutSubtreeIfNeeded()
        let scroll = try XCTUnwrap(view.subviews.compactMap { $0 as? NSScrollView }.first)
        scroll.contentView.scroll(to: NSPoint(x: 0, y: 4500.5))
        let origin = scroll.contentView.bounds.origin
        let paths = (5..<100).map { root.appendingPathComponent(String(format: "row%03d.txt", $0)).path }
        for path in paths { try FileManager.default.removeItem(atPath: path) }
        _ = IndexUpdater(config: config).apply(paths.map { FSChange(path: $0) }, to: store)
        let next = try XCTUnwrap(Searcher.search(query, options: options, in: store))
        view.refresh(next)
        view.layoutSubtreeIfNeeded()
        XCTAssertEqual(scroll.contentView.bounds.origin, origin)
        view.show(next)
        view.layoutSubtreeIfNeeded()
        XCTAssertLessThan(scroll.contentView.bounds.origin.y, origin.y)
    }
}

extension M26UITests {
    func testWithdrawingAnotherSourceKeepsSurvivingSelectionAndPixels() throws {
        let (rootA, storeA, _) = try fixture(), (rootB, storeB, _) = try fixture()
        defer { try? FileManager.default.removeItem(at: rootA); try? FileManager.default.removeItem(at: rootB) }
        let a = SearchSource(id: "a", displayName: "A", isOnline: true, store: storeA)
        let b = SearchSource(id: "b", displayName: "B", isOnline: true, store: storeB)
        var sources = [a, b]
        let controller = SearchViewController(snapshot: true)
        controller.view.frame = NSRect(origin: .zero, size: Theme.panelSize)
        controller.additionalSources = { sources }
        controller.searchField.text = "row"
        let first = SearchPresentation(try XCTUnwrap(MultiSearcher.search(.parse("row"), in: sources)))
        let row = try XCTUnwrap((0..<first.count).first { first.row($0)?.source.id == "b" })
        controller.present(first, selection: row)
        controller.view.layoutSubtreeIfNeeded()
        let scroll = try XCTUnwrap(controller.results.subviews.compactMap { $0 as? NSScrollView }.first)
        scroll.contentView.scroll(to: NSPoint(x: 0, y: 1234.5))
        let origin = scroll.contentView.bounds.origin, selected = controller.results.selectedItem?.path
        sources = [b]; controller.sourcesChanged()
        let deadline = Date().addingTimeInterval(3)
        while controller.results.result?.sources.count != 1 && Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        XCTAssertEqual(controller.results.result?.sources.count, 1)
        XCTAssertEqual(controller.results.selectedItem?.path, selected)
        XCTAssertEqual(scroll.contentView.bounds.origin, origin)
    }
}

extension M26UITests {
    func testMomentumRefreshWaitsForEndAndKeepsExactPixels() throws {
        let (root, store, _) = try fixture(); defer { try? FileManager.default.removeItem(at: root) }
        let view = ResultsView(frame: NSRect(x: 0, y: 0, width: 760, height: 450))
        let first = SearchPresentation(try XCTUnwrap(Searcher.search(.parse("row"), in: store)))
        view.show(first); view.layoutSubtreeIfNeeded()
        let scroll = try XCTUnwrap(view.subviews.compactMap { $0 as? NSScrollView }.first)
        scroll.contentView.scroll(to: NSPoint(x: 0, y: 1234.5))
        func wheel(momentum: Int64) throws -> NSEvent {
            let cg = try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: 0, wheel2: 0, wheel3: 0))
            cg.setIntegerValueField(.scrollWheelEventMomentumPhase, value: momentum)
            return try XCTUnwrap(NSEvent(cgEvent: cg))
        }
        let began = try wheel(momentum: 1)
        XCTAssertEqual(began.momentumPhase, .began)
        scroll.scrollWheel(with: began)
        let origin = scroll.contentView.bounds.origin
        let next = SearchPresentation(try XCTUnwrap(Searcher.search(.parse("row"), in: store)))
        view.refresh(next)
        RunLoop.main.run(until: Date().addingTimeInterval(0.15))
        XCTAssertTrue(view.result === first)
        XCTAssertEqual(scroll.contentView.bounds.origin, origin)
        let ended = try wheel(momentum: 3)
        XCTAssertEqual(ended.momentumPhase, .ended)
        scroll.scrollWheel(with: ended)
        // The refresh lands one quiet period after the momentum ends; slow CI runners need more than a fixed margin.
        let deadline = Date().addingTimeInterval(2)
        while view.result !== next && Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        XCTAssertTrue(view.result === next)
        XCTAssertEqual(scroll.contentView.bounds.origin, origin)
    }
}

extension M26UITests {
    func testSpaceOnOfflineResultKeepsUnavailableMessage() throws {
        let (root, store, _) = try fixture(); defer { try? FileManager.default.removeItem(at: root) }
        let source = SearchSource(id: "archive", displayName: "Archive", isOnline: false, store: store)
        let controller = SearchViewController(snapshot: true)
        // The native preview panel is process-wide and can still be on screen from an earlier test,
        // so check that the key press leaves it as it was.
        let previewVisible = controller.quickLook.isVisible
        controller.present(SearchPresentation(try XCTUnwrap(MultiSearcher.search(.parse("row"), in: [source]))))
        controller.results.onPointerSelection?()
        XCTAssertTrue(controller.handleKey(key(49, characters: " ")))
        XCTAssertEqual(controller.footer.text, L10n.text("source.unavailable", "Archive"))
        XCTAssertEqual(controller.quickLook.isVisible, previewVisible)
    }
    func testFileTypeCoverageIncludesAdditionalSources() throws {
        let (rootA, storeA, _) = try fixture(), (rootB, storeB, _) = try fixture()
        defer { try? FileManager.default.removeItem(at: rootA); try? FileManager.default.removeItem(at: rootB) }
        storeA.coverage.buckets[.fileType] = CoverageBucket(count: 2, examples: ["/a/file.log"])
        storeB.coverage.buckets[.fileType] = CoverageBucket(count: 3, examples: ["/b/file.log"])
        let model = SettingsModel(snapshotStore: storeA, snapshot: true)
        model.additionalSources = { [SearchSource(id: "b", displayName: "B", isOnline: false, store: storeB)] }
        model.refresh()
        XCTAssertEqual(model.coverage[.fileType].count, 5)
        XCTAssertEqual(model.coverage[.fileType].examples, ["/a/file.log", "/b/file.log"])
    }
}
