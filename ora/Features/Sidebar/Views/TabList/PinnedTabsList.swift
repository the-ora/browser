import SwiftData
import SwiftUI

struct PinnedTabsList: View {
    let container: TabContainer
    let folders: [Folder]
    /// Pinned tabs outside folders.
    let tabs: [Tab]
    @Binding var draggedItem: UUID?
    let onDrag: (UUID) -> NSItemProvider
    let onSelect: (Tab) -> Void
    let onPinToggle: (Tab) -> Void
    let onFavoriteToggle: (Tab) -> Void
    let onClose: (Tab) -> Void
    let onDuplicate: (Tab) -> Void
    let onMoveToContainer: (Tab, TabContainer) -> Void
    let containers: [TabContainer]
    @EnvironmentObject var tabManager: TabManager
    @Environment(\.theme) var theme

    var body: some View {
        VStack(spacing: 8) {
            Text("Pinned")
                .font(.callout)
                .foregroundColor(theme.mutedForeground)
                .padding(.top, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .contextMenu {
                    Button {
                        tabManager.createFolder(in: container)
                    } label: {
                        Label("New Folder", systemImage: "folder.badge.plus")
                    }
                }
            // Folders sit above the loose pinned tabs, like in Arc.
            ForEach(folders) { folder in
                FolderItem(folder: folder, draggedItem: $draggedItem)
                if folder.isOpened {
                    ForEach(container.pinnedTabs(in: folder)) { tab in
                        tabRow(tab)
                            .padding(.leading, 16)
                    }
                }
            }
            // Also under folders: the place to drop a tab out of them.
            if tabs.isEmpty {
                EmptyPinnedTabs()
            } else {
                ForEach(tabs) { tab in
                    tabRow(tab)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onDrop(
            of: [.text],
            delegate: SectionDropDelegate(
                items: tabs,
                draggedItem: $draggedItem,
                targetSection: .pinned,
                tabManager: tabManager
            )
        )
    }

    private func tabRow(_ tab: Tab) -> some View {
        TabItem(
            tab: tab,
            isSelected: tabManager.isActive(tab),
            isDragging: draggedItem == tab.id,
            onTap: { onSelect(tab) },
            onPinToggle: { onPinToggle(tab) },
            onFavoriteToggle: { onFavoriteToggle(tab) },
            onClose: { onClose(tab) },
            onDuplicate: { onDuplicate(tab) },
            onMoveToContainer: { onMoveToContainer(tab, $0) },
            availableContainers: containers
        )
        .onDrag { onDrag(tab.id) }
        .onDrop(
            of: [.text],
            delegate: TabDropDelegate(
                item: tab,
                draggedItem: $draggedItem,
                targetSection: .pinned
            )
        )
    }
}
