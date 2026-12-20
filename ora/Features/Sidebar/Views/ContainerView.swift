import SwiftUI

struct ContainerView: View {
    let container: TabContainer
    let selectedContainer: String
    let containers: [TabContainer]

    @EnvironmentObject var appState: AppState
    @EnvironmentObject var toolbarManager: ToolbarManager
    @EnvironmentObject var tabManager: TabManager
    @EnvironmentObject var privacyMode: PrivacyMode
    @EnvironmentObject var toastManager: ToastManager

    @ObservedObject private var settings = SettingsStore.shared

    @State private var draggedItem: UUID?
    /// Identifies the current drag, so a late end of a previous one (even of
    /// the same tab) does not cancel it.
    @State private var dragSession: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if toolbarManager.isToolbarHidden {
                SidebarURLDisplay()
            }
            if !privacyMode.isPrivate {
                if showsSection(favoriteTabs) {
                    FavTabsGrid(
                        tabs: favoriteTabs,
                        draggedItem: $draggedItem,
                        onDrag: dragTab,
                        selectedContainerId: selectedContainer,
                        onSelect: selectTab,
                        onFavoriteToggle: toggleFavorite,
                        onClose: removeTab,
                        onDuplicate: duplicateTab,
                        onMoveToContainer: moveTab
                    )
                }
            } else {
                VStack(alignment: .center, spacing: 8) {
                    Text("Private Browsing")
                        .font(.title2)
                        .fontWeight(.semibold)
                        .foregroundColor(.primary)

                    Text("Your activity is not being saved")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .padding()
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.gray.opacity(0.1))
                )
                .padding(.horizontal)
            }

            // The tab list fills the sidebar, so its empty space under the
            // tabs also zooms the window on a double click.
            GeometryReader { scrollArea in
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        if !privacyMode.isPrivate, showsSection(pinnedTabs) {
                            PinnedTabsList(
                                container: container,
                                folders: container.sortedFolders,
                                tabs: pinnedTabs,
                                draggedItem: $draggedItem,
                                onDrag: dragTab,
                                onSelect: selectTab,
                                onPinToggle: togglePin,
                                onFavoriteToggle: toggleFavorite,
                                onClose: removeTab,
                                onDuplicate: duplicateTab,
                                onMoveToContainer: moveTab,
                                containers: containers
                            )
                            Divider()
                        }
                        NormalTabsList(
                            tabs: normalTabs,
                            draggedItem: $draggedItem,
                            onDrag: dragTab,
                            onSelect: selectTab,
                            onPinToggle: togglePin,
                            onFavoriteToggle: toggleFavorite,
                            onClose: removeTab,
                            onDuplicate: duplicateTab,
                            onMoveToContainer: moveTab,
                            onAddNewTab: addNewTab
                        )
                    }
                    .frame(minHeight: scrollArea.size.height, alignment: .top)
                    .modifier(DoubleClickToZoomWindow())
                }
            }
        }
        .modifier(OraWindowDragGesture())
    }

    /// Empty Favorites and Pinned sections can be hidden in settings; they
    /// still appear while a tab is dragged, so it can be dropped into them.
    private func showsSection(_ tabs: [Tab]) -> Bool {
        SidebarSectionVisibility.isVisible(
            isEmpty: tabs.isEmpty,
            showsEmptySections: settings.showEmptySidebarSections,
            isDraggingTab: draggedItem != nil
        )
    }

    private var favoriteTabs: [Tab] {
        return container.tabs
            .sorted(by: { $0.order > $1.order })
            .filter { $0.type == .fav }
    }

    /// Pinned tabs outside folders; folders list their own.
    private var pinnedTabs: [Tab] {
        container.pinnedTabs(in: nil)
    }

    private var normalTabs: [Tab] {
        return container.tabs
            .sorted(by: { $0.order > $1.order })
            .filter { $0.type == .normal }
    }

    private func addNewTab() {
        appState.showLauncher = true
    }

    private func removeTab(_ tab: Tab) {
        tabManager.closeTab(tab: tab)
    }

    private func togglePin(_ tab: Tab) {
        tabManager.togglePinTab(tab)
    }

    private func toggleFavorite(_ tab: Tab) {
        tabManager.toggleFavTab(tab)
    }

    private func selectTab(_ tab: Tab) {
        tabManager.activateTab(tab)
    }

    private func moveTab(
        _ tab: Tab,
        _ newContainer: TabContainer
    ) {
        tabManager
            .moveTabToContainer(
                tab,
                toContainer: newContainer
            )
        toastManager.show(
            "Moved to \(newContainer.emoji) \(newContainer.name)",
            icon: .system("arrow.right.arrow.left")
        )
    }

    private func dragTab(_ tabId: UUID) -> NSItemProvider {
        let session = UUID()
        dragSession = session
        draggedItem = tabId
        let provider = TabItemProvider(object: tabId.uuidString as NSString)
        // The provider may be released after the next drag has started: only
        // end the drag it belongs to.
        provider.didEnd = {
            guard dragSession == session else { return }
            dragSession = nil
            draggedItem = nil
        }
        return provider
    }

    private func duplicateTab(_ tab: Tab) {
        tabManager.duplicateTab(tab)
    }
}

/// Lets the window be moved by dragging the sidebar's empty space. The
/// gesture sits behind the tabs, so it never competes with a tab drag: on top
/// of them it could hijack the drag, which then stuck to the mouse.
private struct OraWindowDragGesture: ViewModifier {
    func body(content: Content) -> some View {
        content.background {
            Color.clear
                .contentShape(Rectangle())
                .modifier(WindowDragArea())
        }
    }
}

private struct WindowDragArea: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 15.0, *) {
            content.gesture(WindowDragGesture())
        } else {
            content.gesture(BackportWindowDragGesture())
        }
    }
}

private struct BackportWindowDragGesture: Gesture {
    struct Value: Equatable {
        static func == (lhs: Value, rhs: Value) -> Bool {
            true
        }
    }

    var body: some Gesture<Value> {
        DragGesture()
            .onChanged { _ in
                guard let win = NSApp.keyWindow, let event = NSApp.currentEvent else {
                    return
                }

                win.performDrag(with: event)
            }
            .map { _ in Value() }
    }
}

class TabItemProvider: NSItemProvider {
    var didEnd: (() -> Void)?
    deinit {
        didEnd?()
    }
}

enum SidebarSectionVisibility {
    static func isVisible(isEmpty: Bool, showsEmptySections: Bool, isDraggingTab: Bool) -> Bool {
        !isEmpty || showsEmptySections || isDraggingTab
    }
}
