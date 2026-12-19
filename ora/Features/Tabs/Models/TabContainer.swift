import Foundation
import SwiftData

// MARK: - TabContainer

@Model
class TabContainer: ObservableObject, Identifiable {
    var id: UUID
    var name: String
    var emoji: String
    var createdAt: Date
    var lastAccessedAt: Date

    @Relationship(deleteRule: .cascade) var tabs: [Tab] = []
    @Relationship(deleteRule: .cascade) var folders: [Folder] = []
    @Relationship var history: [History] = []

    init(
        id: UUID = UUID(),
        name: String = "Default",
        isActive: Bool = true,
        emoji: String = "💩"
    ) {
        let nowDate = Date()
        self.id = id
        self.name = name
        self.emoji = emoji
        self.createdAt = nowDate
        self.lastAccessedAt = nowDate
    }

    /// Moves a tab onto another one, in the other's section (favorites,
    /// pinned or normal), like a list: dragged down it goes after the target,
    /// dragged up before it, from another section in its place. Only that
    /// section's tabs are renumbered, so the other sections never move.
    func moveTab(_ moved: Tab, onto target: Tab) {
        guard moved.id != target.id else { return }
        // A tab from another section, or entering or leaving a folder, is new
        // to the list it lands in, so it takes the target's place.
        let joinsAnotherList = moved.type != target.type || moved.folder?.id != target.folder?.id
        var ids = displayedTabs(of: target.type).map(\.id)
        if joinsAnotherList {
            ids.removeAll { $0 == moved.id }
        }
        if moved.type != target.type {
            moved.switchSections(from: moved, to: target)
        }
        // Dropped among a folder's tabs it joins the folder, elsewhere it leaves it.
        moved.folder = target.folder
        renumber(TabReordering.reordered(ids, moving: moved.id, onto: target.id))
    }

    /// Puts a tab right after another one, in the other's section (a
    /// duplicated tab next to its original).
    func placeTab(_ tab: Tab, after target: Tab) {
        guard tab.id != target.id else { return }
        let ids = displayedTabs(of: target.type).map(\.id)
        if tab.type != target.type {
            tab.switchSections(from: tab, to: target)
        }
        tab.folder = target.folder
        renumber(TabReordering.inserted(ids, inserting: tab.id, after: target.id))
    }

    /// A section's tabs in the order the sidebar shows them: same sort as the
    /// sidebar lists, so tabs sharing an order are seen in the same places.
    private func displayedTabs(of type: TabType) -> [Tab] {
        tabs
            .sorted { $0.order > $1.order }
            .filter { $0.type == type }
    }

    /// Gives the tabs, in display order, distinct orders (highest first).
    private func renumber(_ orderedIDs: [UUID]) {
        let tabsByID = Dictionary(tabs.map { ($0.id, $0) }) { first, _ in first }
        for (index, id) in orderedIDs.enumerated() {
            tabsByID[id]?.order = orderedIDs.count - index
        }
    }
}

// MARK: - Folders

/// Folders group pinned tabs (the-ora/browser#182). They sit at the top of the
/// Pinned section, and their tabs stay pinned tabs: a folder only filters the
/// section, so the section keeps a single order and dragging works as before.
extension TabContainer {
    /// Folders in the order the sidebar shows them, highest order first.
    var sortedFolders: [Folder] {
        folders.sorted { $0.order > $1.order }
    }

    /// Pinned tabs of a folder, or the ones outside any folder for `nil`, in
    /// display order.
    func pinnedTabs(in folder: Folder?) -> [Tab] {
        displayedTabs(of: .pinned).filter { $0.folder?.id == folder?.id }
    }

    /// Pinned tabs as the sidebar lists them: tabs of expanded folders first,
    /// then the ones outside folders.
    var visiblePinnedTabs: [Tab] {
        sortedFolders.filter(\.isOpened).flatMap { pinnedTabs(in: $0) } + pinnedTabs(in: nil)
    }

    /// Adds an expanded folder above the others.
    @discardableResult
    func addFolder(named name: String) -> Folder {
        let order = (folders.map(\.order).max() ?? 0) + 1
        let folder = Folder(name: name, order: order, container: self)
        modelContext?.insert(folder)
        folders.append(folder)
        return folder
    }

    /// Puts a tab at the end of a folder, pinning it first if needed.
    func moveTab(_ tab: Tab, into folder: Folder) {
        guard tab.folder?.id != folder.id else { return }
        if tab.type != .pinned {
            tab.type = .pinned
            tab.savedURL = tab.url
        }
        let ids = displayedTabs(of: .pinned).map(\.id)
        let lastInFolder = pinnedTabs(in: folder).last?.id
        tab.folder = folder
        if let lastInFolder {
            renumber(TabReordering.inserted(ids, inserting: tab.id, after: lastInFolder))
        } else {
            renumber(TabReordering.movedToFront(ids, moving: [tab.id]))
        }
    }

    /// Takes a tab out of its folder: it stays pinned, first under the folders,
    /// right below where it was.
    func removeTabFromFolder(_ tab: Tab) {
        guard tab.folder != nil else { return }
        tab.folder = nil
        renumber(TabReordering.movedToFront(displayedTabs(of: .pinned).map(\.id), moving: [tab.id]))
    }

    /// Deletes a folder but not its tabs: they go back to Pinned, in their
    /// order, first under the remaining folders (where the folder was).
    func deleteFolder(_ folder: Folder) {
        let released = pinnedTabs(in: folder)
        for tab in released {
            tab.folder = nil
        }
        renumber(TabReordering.movedToFront(displayedTabs(of: .pinned).map(\.id), moving: released.map(\.id)))
        modelContext?.delete(folder)
    }
}

/// Reordering of a section's tabs, in display order.
enum TabReordering {
    /// `ids` with `moving` placed at `target`'s position: after it when moving
    /// down, before it when moving up.
    static func reordered(_ ids: [UUID], moving: UUID, onto target: UUID) -> [UUID] {
        guard moving != target, let targetIndex = ids.firstIndex(of: target) else { return ids }
        var result = ids
        if let movingIndex = result.firstIndex(of: moving) {
            result.remove(at: movingIndex)
        }
        result.insert(moving, at: min(targetIndex, result.count))
        return result
    }

    /// `ids` with `inserting` placed right after `target` (taken out of its
    /// previous place if it was already there).
    static func inserted(_ ids: [UUID], inserting: UUID, after target: UUID) -> [UUID] {
        guard inserting != target else { return ids }
        var result = ids.filter { $0 != inserting }
        guard let targetIndex = result.firstIndex(of: target) else { return ids }
        result.insert(inserting, at: targetIndex + 1)
        return result
    }

    /// `ids` with `moving`, in its given order, first (taken out of their
    /// previous places).
    static func movedToFront(_ ids: [UUID], moving: [UUID]) -> [UUID] {
        let movingSet = Set(moving)
        return moving + ids.filter { !movingSet.contains($0) }
    }
}
