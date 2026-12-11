@testable import Ora
import Testing

/// Empty Favorites and Pinned sections can be hidden (the-ora/browser#158).
struct SidebarSectionVisibilityTests {
    @Test func sectionWithTabsIsAlwaysShown() {
        #expect(SidebarSectionVisibility.isVisible(isEmpty: false, showsEmptySections: false, isDraggingTab: false))
    }

    @Test func emptySectionIsShownByDefault() {
        #expect(SidebarSectionVisibility.isVisible(isEmpty: true, showsEmptySections: true, isDraggingTab: false))
    }

    @Test func emptySectionIsHiddenWhenTheSettingIsOff() {
        #expect(!SidebarSectionVisibility.isVisible(isEmpty: true, showsEmptySections: false, isDraggingTab: false))
    }

    @Test func hiddenEmptySectionAppearsWhileATabIsDragged() {
        #expect(SidebarSectionVisibility.isVisible(isEmpty: true, showsEmptySections: false, isDraggingTab: true))
    }
}
