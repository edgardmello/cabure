import XCTest
@testable import CabureCore

final class LegacyDataMigrationTests: XCTestCase {
    private var root: URL!
    private var defaults: UserDefaults!
    private var suite: String!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("LegacyMigration-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        suite = "LegacyDataMigrationTests." + UUID().uuidString
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    }

    override func tearDownWithError() throws {
        defaults.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: root)
    }

    private var legacy: URL { root.appendingPathComponent("Oil Find") }
    private var current: URL { root.appendingPathComponent("Cabure") }

    private func write(_ relative: String, in folder: URL) throws {
        let url = folder.appendingPathComponent(relative)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(relative.utf8).write(to: url)
    }

    private func migrate(preferences: [String: Any]? = nil) {
        LegacyDataMigration.runIfNeeded(defaults: defaults, legacyPreferences: { preferences },
                                        legacyDirectory: legacy, directory: current, indexExtension: "cabure")
    }

    func testCopiesFolderAndRenamesIndexFiles() throws {
        for file in ["index.oilfind", "external-drives/ABC.oilfind", "external-drives/drives.json", "ai-topics/index.sqlite"] {
            try write(file, in: legacy)
        }
        migrate()
        let names = ["index.cabure", "external-drives/ABC.cabure", "external-drives/drives.json", "ai-topics/index.sqlite"]
        for name in names { XCTAssertTrue(FileManager.default.fileExists(atPath: current.appendingPathComponent(name).path), name) }
        XCTAssertEqual(try String(contentsOf: current.appendingPathComponent("index.cabure"), encoding: .utf8), "index.oilfind")
        XCTAssertTrue(FileManager.default.fileExists(atPath: legacy.appendingPathComponent("index.oilfind").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent(".Cabure.migrating").path))
        XCTAssertTrue(defaults.bool(forKey: LegacyDataMigration.completedKey))
    }

    func testKeepsExistingDataAndPreferences() throws {
        try write("index.oilfind", in: legacy)
        try write("index.cabure", in: current)
        defaults.set("mine", forKey: "hotkey")
        migrate(preferences: ["hotkey": "theirs", "showSearchAtLaunch": true, "automaticUpdates": true])
        XCTAssertEqual(try String(contentsOf: current.appendingPathComponent("index.cabure"), encoding: .utf8), "index.cabure")
        XCTAssertFalse(FileManager.default.fileExists(atPath: current.appendingPathComponent("index.oilfind").path))
        XCTAssertEqual(defaults.string(forKey: "hotkey"), "mine")
        XCTAssertTrue(defaults.bool(forKey: "showSearchAtLaunch"))
        XCTAssertNil(defaults.object(forKey: "automaticUpdates"))
    }

    func testReplacesFolderWithoutMainIndex() throws {
        try write("index.oilfind", in: legacy)
        try write("content-index/content.sqlite", in: legacy)
        try write("content-index/content.sqlite", in: current)
        try write("ai-topics/index.sqlite", in: current)
        migrate()
        XCTAssertEqual(try String(contentsOf: current.appendingPathComponent("index.cabure"), encoding: .utf8), "index.oilfind")
        XCTAssertEqual(try String(contentsOf: current.appendingPathComponent("content-index/content.sqlite"), encoding: .utf8),
                       "content-index/content.sqlite")
        XCTAssertFalse(FileManager.default.fileExists(atPath: current.appendingPathComponent("ai-topics").path))
        XCTAssertTrue(defaults.bool(forKey: LegacyDataMigration.completedKey))
    }

    func testRunsOnlyOnce() throws {
        migrate(preferences: ["first": 1])
        try write("index.oilfind", in: legacy)
        migrate(preferences: ["second": 2])
        XCTAssertEqual(defaults.integer(forKey: "first"), 1)
        XCTAssertNil(defaults.object(forKey: "second"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: current.path))
    }

    func testDoesNothingWhenLocationsMatch() throws {
        try write("index.oilfind", in: legacy)
        LegacyDataMigration.runIfNeeded(defaults: defaults, legacyPreferences: { nil },
                                        legacyDirectory: legacy, directory: legacy, indexExtension: "oilfind")
        XCTAssertTrue(FileManager.default.fileExists(atPath: legacy.appendingPathComponent("index.oilfind").path))
        XCTAssertTrue(defaults.bool(forKey: LegacyDataMigration.completedKey))
    }
}
