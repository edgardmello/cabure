import Foundation

/// Searches the user acted on, newest first, so an elaborate query can be found again.
enum SearchHistory {
    static let storageKey = "searchHistory"
    static let enabledKey = "searchHistoryEnabled"
    static let limit = 50

    static func isEnabled(in preferences: UserDefaults) -> Bool {
        preferences.object(forKey: enabledKey) as? Bool ?? true
    }

    static func load(from preferences: UserDefaults) -> [QuickFilter] {
        guard let data = preferences.data(forKey: storageKey),
              let entries = try? JSONDecoder().decode([QuickFilter].self, from: data) else { return [] }
        return entries.filter { worthKeeping($0) && ($0.kind.map { (1...8).contains($0) } ?? true) }
    }

    /// Puts the search on top, dropping an older copy of it and anything past the limit.
    static func record(_ search: QuickFilter, in preferences: UserDefaults) {
        guard isEnabled(in: preferences), worthKeeping(search) else { return }
        let older = load(from: preferences).filter { !$0.sameSearch(as: search) }
        save(Array(([search] + older).prefix(limit)), to: preferences)
    }

    static func remove(_ search: QuickFilter, in preferences: UserDefaults) {
        save(load(from: preferences).filter { !$0.sameSearch(as: search) }, to: preferences)
    }

    static func clear(in preferences: UserDefaults) {
        preferences.removeObject(forKey: storageKey)
    }

    private static func save(_ entries: [QuickFilter], to preferences: UserDefaults) {
        if let data = try? JSONEncoder().encode(entries) { preferences.set(data, forKey: storageKey) }
    }

    private static func worthKeeping(_ search: QuickFilter) -> Bool {
        !search.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
