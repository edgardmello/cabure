import Foundation

/// Carries data over from Oil Find, the name this app was renamed from: its preferences domain and
/// its Application Support folder, with index files renamed to the current extension.
/// Runs until it succeeds once and never modifies the original data.
public enum LegacyDataMigration {
    public static let legacyPreferencesDomain = "com.oiloil.find"
    public static let legacyFolderName = "Oil Find"
    public static let legacyIndexExtension = "oilfind"
    public static let completedKey = "legacyDataMigrationCompleted"
    /// Settings of features this app no longer has.
    static let droppedKeys: Set<String> = ["automaticUpdates", "skippedUpdateVersion", completedKey]

    public static var legacySupportDirectory: URL {
        AppIdentity.supportDirectory.deletingLastPathComponent().appendingPathComponent(legacyFolderName, isDirectory: true)
    }

    public static func runIfNeeded(
        defaults: UserDefaults = .standard,
        legacyPreferences: () -> [String: Any]? = { UserDefaults.standard.persistentDomain(forName: legacyPreferencesDomain) },
        legacyDirectory: URL = legacySupportDirectory,
        directory: URL = AppIdentity.supportDirectory,
        indexExtension: String = AppIdentity.indexExtension
    ) {
        guard !defaults.bool(forKey: completedKey) else { return }
        for (key, value) in legacyPreferences() ?? [:] where !droppedKeys.contains(key) && defaults.object(forKey: key) == nil {
            defaults.set(value, forKey: key)
        }
        do {
            try copyFolder(from: legacyDirectory, to: directory, indexExtension: indexExtension)
            defaults.set(true, forKey: completedKey)
        } catch {
            NSLog("Caburé migration from %@ failed: %@", legacyDirectory.path, error.localizedDescription)
        }
    }

    /// Copies into a sibling first and moves it into place, so a failed copy never leaves a partial folder
    /// that a later launch would mistake for finished work.
    private static func copyFolder(from source: URL, to destination: URL, indexExtension: String) throws {
        let files = FileManager.default
        guard source.standardizedFileURL != destination.standardizedFileURL,
              files.fileExists(atPath: source.path), !files.fileExists(atPath: destination.path) else { return }
        let staging = destination.deletingLastPathComponent().appendingPathComponent("." + destination.lastPathComponent + ".migrating")
        try? files.removeItem(at: staging)
        do {
            try files.copyItem(at: source, to: staging)
            if indexExtension != legacyIndexExtension, let items = files.enumerator(at: staging, includingPropertiesForKeys: nil) {
                for case let item as URL in items where item.pathExtension == legacyIndexExtension {
                    try files.moveItem(at: item, to: item.deletingPathExtension().appendingPathExtension(indexExtension))
                }
            }
            try files.moveItem(at: staging, to: destination)
        } catch {
            try? files.removeItem(at: staging)
            throw error
        }
    }
}
