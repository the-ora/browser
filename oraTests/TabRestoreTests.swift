@testable import Ora
import SwiftData
import Testing

/// Reopening closed tabs must not go through SwiftData undo, which could
/// clear a tab's required container and crash (the-ora/browser#161).
@MainActor
struct TabRestoreTests {
    private func makeTabManager() throws -> TabManager {
        let container = try ModelConfiguration.createOraContainer(isPrivate: true)
        return TabManager(
            modelContainer: container,
            modelContext: ModelContext(container),
            mediaController: MediaController()
        )
    }

    @Test func modelChangesAreNotRecordedForUndo() throws {
        let tabManager = try makeTabManager()
        #expect(tabManager.modelContext.undoManager == nil)
    }

    @Test func reopeningWithNothingClosedChangesNothing() throws {
        let tabManager = try makeTabManager()
        let tabCount = tabManager.activeContainer?.tabs.count

        for _ in 0 ..< 10 {
            tabManager.restoreLastTab()
        }

        #expect(tabManager.activeContainer?.tabs.count == tabCount)
        #expect(tabManager.activeTab == nil)
    }
}
