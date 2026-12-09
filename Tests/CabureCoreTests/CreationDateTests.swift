import XCTest
import Foundation
@testable import CabureCore

final class CreationDateTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: root) }

    // Creation order is the reverse of modification order, so a mix-up between the two shows.
    private func scannedStore() throws -> IndexStore {
        let base = Date(timeIntervalSince1970: 1_600_000_000)
        for (index, name) in ["older.txt", "middle.txt", "newer.txt"].enumerated() {
            let url = root.appendingPathComponent(name)
            try Data().write(to: url)
            try FileManager.default.setAttributes([.creationDate: base.addingTimeInterval(Double(index) * 86_400),
                                                   .modificationDate: base.addingTimeInterval(Double(10 - index) * 86_400)],
                                                  ofItemAtPath: url.path)
        }
        let config = IndexConfig(rootPath: root.path)
        return IndexStore(scan: try XCTUnwrap(Scanner(config: config, threads: 1).run()), config: config)
    }

    private func names(_ store: IndexStore, sort: SortKey, ascending: Bool) throws -> [String] {
        let result = try XCTUnwrap(Searcher.search(Query.parse("txt"), options: SearchOptions(sort: sort, ascending: ascending), in: store))
        return result.items.map { store.name($0) }
    }

    func testScanRecordsCreationDatesAndSortsByThem() throws {
        let store = try scannedStore()
        XCTAssertTrue(store.hasCreationDates)
        XCTAssertEqual(try names(store, sort: .created, ascending: true), ["older.txt", "middle.txt", "newer.txt"])
        XCTAssertEqual(try names(store, sort: .created, ascending: false), ["newer.txt", "middle.txt", "older.txt"])
        XCTAssertEqual(try names(store, sort: .modified, ascending: true), ["newer.txt", "middle.txt", "older.txt"])
        let older = try XCTUnwrap(try XCTUnwrap(Searcher.search(Query.parse("older"), in: store)).items.first)
        XCTAssertEqual(store.created(older), Date(timeIntervalSince1970: 1_600_000_000))
    }

    func testSavedIndexKeepsCreationDates() throws {
        let store = try scannedStore()
        let path = root.appendingPathComponent("index.db").path
        try store.save(to: path)
        let loaded = try XCTUnwrap(IndexStore.load(from: path))
        XCTAssertTrue(loaded.hasCreationDates)
        XCTAssertEqual(Array(UnsafeBufferPointer(start: loaded.btime, count: loaded.count)),
                       Array(UnsafeBufferPointer(start: store.btime, count: store.count)))
    }

    func testIndexFromBeforeCreationDatesLoadsWithoutThem() throws {
        let store = try scannedStore()
        let path = root.appendingPathComponent("index.db").path
        try store.save(to: path)
        // Rewrite as version 3: the same layout without the creation-time block that follows mtime.
        var data = try Data(contentsOf: URL(fileURLWithPath: path))
        data[8] = 3
        let entries = store.count, rootLength = store.rootPath.utf8.count
        let btimeStart = 256 + rootLength + (entries + 1) * 4 + entries * 12
        data.removeSubrange(btimeStart..<(btimeStart + entries * 4))
        try data.write(to: URL(fileURLWithPath: path))

        let legacy = try XCTUnwrap(IndexStore.load(from: path))
        XCTAssertFalse(legacy.hasCreationDates)
        XCTAssertEqual(legacy.count, store.count)
        XCTAssertTrue((0..<legacy.count).allSatisfy { legacy.created(UInt32($0)) == nil })
        XCTAssertEqual((0..<legacy.count).map { legacy.name(UInt32($0)) }, (0..<store.count).map { store.name(UInt32($0)) })

        // Saving it again must not claim creation dates it never had.
        try legacy.save(to: path)
        XCTAssertFalse(try XCTUnwrap(IndexStore.load(from: path)).hasCreationDates)
    }

    func testInsertedEntryKeepsItsCreationDate() throws {
        let store = try scannedStore()
        let id = store.write {
            Array("added.txt".utf8).withUnsafeBufferPointer {
                store.insert(parent: 0, name: $0, attrs: EntryAttrs(type: 0, mtime: 1_700_000_000, btime: 1_650_000_000))
            }
        }
        XCTAssertEqual(store.created(id), Date(timeIntervalSince1970: 1_650_000_000))
        XCTAssertEqual(store.compacted().created(id), Date(timeIntervalSince1970: 1_650_000_000))
    }
}
