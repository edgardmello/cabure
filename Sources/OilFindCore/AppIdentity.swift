import Foundation

/// Where the app keeps its data and which preferences domain it uses.
/// Code that needs the data folder, an index path or the preferences domain reads it from here.
public enum AppIdentity {
    /// The app's preferences domain, for tools that run outside the app bundle.
    public static let preferencesDomain = "com.oiloil.find"
    public static let folderName = "Oil Find"
    public static let indexExtension = "oilfind"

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
