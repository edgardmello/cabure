import Foundation

/// Where the app keeps its data and which preferences domain it uses.
/// Code that needs the data folder, an index path or the preferences domain reads it from here.
public enum AppIdentity {
    public static let localBundleIdentifier = "com.edgardmello.local.cabure"
    public static let releaseBundleIdentifier = "com.edgardmello.cabure"
    public static let indexExtension = "cabure"

    /// Local builds keep preferences and data apart from a release install, so both can run side by side.
    /// Tools without a bundle of their own, like the command-line tool, use the local build's data.
    public static var isRelease: Bool { Bundle.main.bundleIdentifier == releaseBundleIdentifier }
    public static var preferencesDomain: String { isRelease ? releaseBundleIdentifier : localBundleIdentifier }
    public static var folderName: String { isRelease ? "Cabure" : "Cabure Local" }

    public static var supportDirectory: URL { library("Application Support") }
    public static var cachesDirectory: URL { library("Caches") }
    /// The app's main file-name index.
    public static var indexURL: URL { supportDirectory.appendingPathComponent("index." + indexExtension) }

    private static func library(_ name: String) -> URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent(name, isDirectory: true)
            .appendingPathComponent(folderName, isDirectory: true)
    }
}
