import XCTest
import Combine
import SQLite3
@testable import CaburePro

final class ContentIndexLaunchTests: XCTestCase {
    private var root: URL!
    private var defaults: UserDefaults!
    private var suite: String!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("ContentIndexLaunch-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        suite = "ContentIndexLaunchTests." + UUID().uuidString
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    }

    override func tearDownWithError() throws {
        defaults.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: root)
    }

    private var databaseURL: URL { root.appendingPathComponent("content.sqlite") }

    private func seed(_ count: Int) throws {
        let database = try ContentIndexDatabase(url: databaseURL)
        database.upsertBatch((0..<count).map { (path: "/file\($0)", mtime: UInt32($0), size: UInt64($0), body: "body \($0)") })
    }

    func testLoadsIndexedFilesInTheBackground() throws {
        try seed(3)
        let manager = ContentSearchManager(defaults: defaults, databaseURL: databaseURL)
        defer { manager.stop() }
        let counted = expectation(description: "file count published")
        let subscription = manager.$indexedFileCount.filter { $0 == 3 }.first().sink { _ in counted.fulfill() }
        wait(for: [counted], timeout: 5)
        subscription.cancel()
        manager.waitForIndexQueue()
        XCTAssertEqual(manager.indexedMeta["/file2"]?.mtime, 2)
        XCTAssertEqual(manager.indexedMeta.count, 3)
    }

    func testMetadataQueryReadsTheCoveringIndex() throws {
        try seed(1)
        let manager = ContentSearchManager(defaults: defaults, databaseURL: databaseURL)
        manager.waitForIndexQueue()
        manager.stop()

        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open_v2(databaseURL.path, &db, SQLITE_OPEN_READONLY, nil), SQLITE_OK)
        defer { sqlite3_close(db) }
        var stmt: OpaquePointer?
        XCTAssertEqual(sqlite3_prepare_v2(db, "EXPLAIN QUERY PLAN SELECT path, mtime, size FROM files;", -1, &stmt, nil), SQLITE_OK)
        defer { sqlite3_finalize(stmt) }
        var plan = ""
        while sqlite3_step(stmt) == SQLITE_ROW { plan += String(cString: sqlite3_column_text(stmt, 3)) }
        XCTAssertTrue(plan.contains("COVERING INDEX files_meta"), plan)
    }

    func testRebuildDuringLaunchLoadLeavesNoOldEntries() throws {
        try seed(50)
        let manager = ContentSearchManager(defaults: defaults, databaseURL: databaseURL)
        defer { manager.stop() }
        manager.rebuildIndex()
        manager.waitForIndexQueue()
        XCTAssertTrue(manager.indexedMeta.isEmpty)
        XCTAssertEqual(try ContentIndexDatabase(url: databaseURL).stats().fileCount, 0)
    }
}
