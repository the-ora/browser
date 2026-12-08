import Foundation

/// Chooses which tabs stay attached to the window (see `TabManager.warmTabs`).
enum WarmTabs {
    /// The active tab plus the most recently used other tabs, at most `limit`
    /// in all. The result is in a stable order (by id), so the stacked views
    /// are never reordered, which would detach and re-attach their pages.
    static func select(activeID: UUID, recentIDs: [UUID], limit: Int) -> [UUID] {
        var selected = [activeID]
        for id in recentIDs where selected.count < max(limit, 1) && !selected.contains(id) {
            selected.append(id)
        }
        return selected.sorted { $0.uuidString < $1.uuidString }
    }
}
