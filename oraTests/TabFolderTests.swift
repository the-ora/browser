import Foundation
@testable import Ora
import SwiftData
import Testing

struct MovedToFrontTests {
    private let ids = (0 ..< 4).map { _ in UUID() }

    @Test func movedTabsComeFirstInTheirGivenOrder() {
        let result = TabReordering.movedToFront(ids, moving: [ids[3], ids[1]])
        #expect(result == [ids[3], ids[1], ids[0], ids[2]])
    }

    @Test func aNewTabIsAddedInFront() {
        let newcomer = UUID()
        #expect(TabReordering.movedToFront(ids, moving: [newcomer]) == [newcomer] + ids)
    }

    @Test func movingNothingChangesNothing() {
        #expect(TabReordering.movedToFront(ids, moving: []) == ids)
    }
}

/// Folders of pinned tabs (the-ora/browser#182), on an in-memory store.
@MainActor
struct TabFolderTests {
    let modelContainer: ModelContainer
    let tabManager: TabManager
    let space: TabContainer

    init() throws {
        modelContainer = try ModelConfiguration.createOraContainer(isPrivate: true)
        tabManager = TabManager(
            modelContainer: modelContainer,
            modelContext: modelContainer.mainContext,
            mediaController: MediaController()
        )
        space = try #require(tabManager.activeContainer)
    }

    /// Comparing ids keeps the expectations quick to type-check.
    private func ids(_ tabs: [Tab]) -> [UUID] {
        tabs.map(\.id)
    }

    /// Pinned tabs listed top to bottom (highest order first).
    private func makePinnedTabs(_ count: Int) throws -> [Tab] {
        try (0 ..< count).map { index in
            try makeTab(type: .pinned, order: count - index)
        }
    }

    private func makeTab(type: TabType, order: Int) throws -> Tab {
        let tab = try Tab(
            url: #require(URL(string: "https://example.com/\(UUID().uuidString)")),
            title: "Tab",
            container: space,
            type: type,
            order: order,
            tabManager: tabManager,
            isPrivate: false
        )
        if type != .normal {
            tab.savedURL = tab.url
        }
        tabManager.modelContext.insert(tab)
        space.tabs.append(tab)
        return tab
    }

    @Test func aNewFolderIsExpandedAndAboveTheOthers() {
        let first = space.addFolder(named: "First")
        let second = space.addFolder(named: "Second")

        #expect(space.sortedFolders.map(\.id) == [second.id, first.id])
        #expect(second.isOpened)
    }

    @Test func aTabMovedIntoAFolderGoesAfterItsTabs() throws {
        let tabs = try makePinnedTabs(3)
        let folder = space.addFolder(named: "Work")
        space.moveTab(tabs[2], into: folder)

        space.moveTab(tabs[0], into: folder)

        #expect(ids(space.pinnedTabs(in: folder)) == ids([tabs[2], tabs[0]]))
        #expect(ids(space.pinnedTabs(in: nil)) == ids([tabs[1]]))
    }

    @Test func aNormalTabMovedIntoAFolderIsPinned() throws {
        let tab = try makeTab(type: .normal, order: 1)
        let folder = space.addFolder(named: "Work")

        space.moveTab(tab, into: folder)

        #expect(tab.type == .pinned)
        #expect(tab.savedURL == tab.url)
        #expect(tab.folder?.id == folder.id)
    }

    @Test func aTabTakenOutOfAFolderStaysPinnedFirstUnderTheFolders() throws {
        let tabs = try makePinnedTabs(3)
        let folder = space.addFolder(named: "Work")
        space.moveTab(tabs[2], into: folder)

        space.removeTabFromFolder(tabs[2])

        #expect(tabs[2].folder == nil)
        #expect(tabs[2].type == .pinned)
        #expect(ids(space.pinnedTabs(in: nil)) == ids([tabs[2], tabs[0], tabs[1]]))
    }

    @Test func deletingAFolderKeepsItsTabsPinnedInTheirOrder() throws {
        let tabs = try makePinnedTabs(4)
        let folder = space.addFolder(named: "Work")
        space.moveTab(tabs[3], into: folder)
        space.moveTab(tabs[1], into: folder)

        tabManager.deleteFolder(folder)

        #expect(space.folders.isEmpty)
        #expect(space.tabs.count == 4)
        let stillPinnedOutsideFolders = tabs.allSatisfy { $0.type == .pinned && $0.folder == nil }
        #expect(stillPinnedOutsideFolders)
        #expect(ids(space.pinnedTabs(in: nil)) == ids([tabs[3], tabs[1], tabs[0], tabs[2]]))
        let storedFolders = try tabManager.modelContext.fetch(FetchDescriptor<Folder>())
        #expect(storedFolders.isEmpty)
    }

    @Test func draggingATabOntoAFolderTabPutsItInTheFolderInThatPlace() throws {
        let tabs = try makePinnedTabs(3)
        let folder = space.addFolder(named: "Work")
        space.moveTab(tabs[0], into: folder)
        space.moveTab(tabs[1], into: folder)

        space.moveTab(tabs[2], onto: tabs[1])

        #expect(tabs[2].folder?.id == folder.id)
        #expect(ids(space.pinnedTabs(in: folder)) == ids([tabs[0], tabs[2], tabs[1]]))
    }

    @Test func draggingAFolderTabOntoAnotherPinnedTabTakesItOut() throws {
        let tabs = try makePinnedTabs(3)
        let folder = space.addFolder(named: "Work")
        space.moveTab(tabs[0], into: folder)

        space.moveTab(tabs[0], onto: tabs[2])

        #expect(tabs[0].folder == nil)
        #expect(ids(space.pinnedTabs(in: nil)) == ids([tabs[1], tabs[0], tabs[2]]))
    }

    @Test func draggingAFolderTabToNormalTabsTakesItOut() throws {
        let pinned = try makePinnedTabs(1)[0]
        let normal = try makeTab(type: .normal, order: 1)
        let folder = space.addFolder(named: "Work")
        space.moveTab(pinned, into: folder)

        space.moveTab(pinned, onto: normal)

        #expect(pinned.type == .normal)
        #expect(pinned.folder == nil)
    }

    @Test func unpinningOrMovingToAnotherSpaceTakesATabOutOfItsFolder() throws {
        let tabs = try makePinnedTabs(2)
        let folder = space.addFolder(named: "Work")
        space.moveTab(tabs[0], into: folder)
        space.moveTab(tabs[1], into: folder)
        let otherSpace = TabContainer(name: "Other")
        tabManager.modelContext.insert(otherSpace)

        tabManager.togglePinTab(tabs[0])
        tabManager.moveTabToContainer(tabs[1], toContainer: otherSpace)

        #expect(tabs[0].folder == nil)
        #expect(tabs[1].folder == nil)
        #expect(folder.tabs.isEmpty)
    }

    @Test func tabsOfCollapsedFoldersAreNotVisible() throws {
        let tabs = try makePinnedTabs(3)
        let open = space.addFolder(named: "Open")
        let closed = space.addFolder(named: "Closed")
        space.moveTab(tabs[2], into: open)
        space.moveTab(tabs[0], into: closed)

        tabManager.toggleFolder(closed)

        #expect(!closed.isOpened)
        #expect(ids(space.visiblePinnedTabs) == ids([tabs[2], tabs[1]]))
    }

    @Test func aFolderMadeFromATabHoldsItAndIsRenamedInPlace() throws {
        let tab = try makePinnedTabs(1)[0]

        let folder = tabManager.createFolder(in: space, with: tab)

        #expect(tab.folder?.id == folder.id)
        #expect(tabManager.folderBeingRenamed == folder.id)
    }

    @Test func aBlankNameKeepsTheFoldersName() {
        let folder = space.addFolder(named: "Work")

        tabManager.renameFolder(folder, to: "  ")
        #expect(folder.name == "Work")

        tabManager.renameFolder(folder, to: " Reading ")
        #expect(folder.name == "Reading")
    }
}
