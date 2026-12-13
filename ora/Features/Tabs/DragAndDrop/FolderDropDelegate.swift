import AppKit
import SwiftUI

/// Dropping a tab on a folder's row puts it at the end of the folder. Unlike
/// tab rows it only acts on drop: moving the tab in while just passing over
/// the row would hide it in a collapsed folder mid-drag.
struct FolderDropDelegate: DropDelegate {
    let folder: Folder
    @Binding var draggedItem: UUID?
    @Binding var isTargeted: Bool
    let tabManager: TabManager

    func validateDrop(info: DropInfo) -> Bool {
        draggedItem != nil
    }

    func dropEntered(info: DropInfo) {
        guard draggedItem != nil else { return }
        performHapticFeedback(pattern: .alignment)
        isTargeted = true
    }

    func dropExited(info: DropInfo) {
        isTargeted = false
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        isTargeted = false
        defer { draggedItem = nil }
        guard let draggedID = draggedItem,
              let moved = folder.container.tabs.first(where: { $0.id == draggedID })
        else { return false }

        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            tabManager.moveTab(moved, to: folder)
        }
        return true
    }
}
