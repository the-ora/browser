import SwiftUI

/// A folder's row in the Pinned section: click to collapse or expand it, drop
/// a tab on it to put the tab inside (the-ora/browser#182).
struct FolderItem: View {
    let folder: Folder
    @Binding var draggedItem: UUID?
    @EnvironmentObject var tabManager: TabManager
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.theme) private var theme

    @State private var isHovering = false
    @State private var isTargeted = false
    @State private var draftName = ""
    @FocusState private var isNameFocused: Bool

    private var isRenaming: Bool {
        tabManager.folderBeingRenamed == folder.id
    }

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: folder.isOpened ? "folder" : "folder.fill")
                .font(.system(size: 12))
                .frame(width: 16, height: 16)
                .foregroundColor(theme.foreground)
            if isRenaming {
                TextField("Folder Name", text: $draftName)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .focused($isNameFocused)
                    .onAppear {
                        draftName = folder.name
                        isNameFocused = true
                    }
                    .onSubmit(commitRename)
                    .onExitCommand(perform: endRenaming)
                    .onChange(of: isNameFocused) { _, focused in
                        if !focused {
                            commitRename()
                        }
                    }
            } else {
                Text(folder.name)
                    .font(.system(size: 13))
                    .foregroundColor(theme.foreground)
                    .lineLimit(1)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(theme.mutedForeground)
                .rotationEffect(.degrees(folder.isOpened ? 90 : 0))
        }
        .padding(8)
        .background(backgroundColor, in: .rect(cornerRadius: 10))
        .contentShape(ConditionallyConcentricRectangle(cornerRadius: 10))
        .onTapGesture {
            guard !isRenaming else { return }
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                tabManager.toggleFolder(folder)
            }
        }
        .onHover { isHovering = $0 }
        .contextMenu {
            Button {
                tabManager.folderBeingRenamed = folder.id
            } label: {
                Label("Rename Folder", systemImage: "pencil")
            }
            Divider()
            Button(role: .destructive) {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                    tabManager.deleteFolder(folder)
                }
            } label: {
                Label("Delete Folder", systemImage: "trash")
            }
        }
        .onDrop(
            of: [.text],
            delegate: FolderDropDelegate(
                folder: folder,
                draggedItem: $draggedItem,
                isTargeted: $isTargeted,
                tabManager: tabManager
            )
        )
    }

    private var backgroundColor: Color {
        if isTargeted {
            return theme.activeTabBackground.opacity(0.3)
        } else if isHovering {
            return theme.activeTabBackground.opacity(colorScheme == .dark ? 0.3 : 0.1)
        }
        return .clear
    }

    private func commitRename() {
        guard isRenaming else { return }
        tabManager.renameFolder(folder, to: draftName)
        endRenaming()
    }

    private func endRenaming() {
        if isRenaming {
            tabManager.folderBeingRenamed = nil
        }
    }
}
