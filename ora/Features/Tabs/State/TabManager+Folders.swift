import SwiftData
import SwiftUI

// MARK: - Folder Public API's

/// Folders of pinned tabs (the-ora/browser#182).
extension TabManager {
    /// Adds a folder to the Pinned section, with `tab` in it if given.
    @discardableResult
    func createFolder(in container: TabContainer, with tab: Tab? = nil) -> Folder {
        let folder = container.addFolder(named: "New Folder")
        if let tab {
            container.moveTab(tab, into: folder)
        }
        try? modelContext.save()
        folderBeingRenamed = folder.id
        return folder
    }

    func renameFolder(_ folder: Folder, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            folder.name = trimmed
            try? modelContext.save()
        }
    }

    func toggleFolder(_ folder: Folder) {
        folder.isOpened.toggle()
        try? modelContext.save()
    }

    /// Deletes the folder only: its tabs go back to the Pinned section.
    func deleteFolder(_ folder: Folder) {
        folder.container.deleteFolder(folder)
        try? modelContext.save()
    }

    func moveTab(_ tab: Tab, to folder: Folder) {
        tab.container.moveTab(tab, into: folder)
        try? modelContext.save()
    }

    func removeTabFromFolder(_ tab: Tab) {
        tab.container.removeTabFromFolder(tab)
        try? modelContext.save()
    }
}
