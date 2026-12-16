import Foundation
@testable import Ora
import Testing

struct SiteZoomStoreTests {
    private let store: SiteZoomStore

    init() {
        let suite = "SiteZoomStoreTests.\(UUID().uuidString)"
        store = SiteZoomStore(defaults: UserDefaults(suiteName: suite)!)
    }

    @Test func anUnknownSiteIsAtActualSize() {
        #expect(store.zoom(for: "example.com") == 1.0)
        #expect(store.zoom(for: nil) == 1.0)
    }

    @Test func savesTheZoomOfASite() {
        store.setZoom(1.25, for: "example.com")
        #expect(store.zoom(for: "example.com") == 1.25)
        #expect(store.zoom(for: "other.com") == 1.0)
    }

    @Test func actualSizeRemovesTheSavedZoom() {
        store.setZoom(1.5, for: "example.com")
        store.setZoom(1.0, for: "example.com")
        #expect(store.zoom(for: "example.com") == 1.0)
    }

    @Test func hostDropsWwwAndCase() {
        #expect(SiteZoomStore.host(for: URL(string: "https://WWW.Example.com/a")) == "example.com")
        #expect(SiteZoomStore.host(for: URL(string: "https://docs.example.com")) == "docs.example.com")
    }

    @Test func aURLWithoutAHostHasNoSite() {
        #expect(SiteZoomStore.host(for: URL(string: "about:blank")) == nil)
        #expect(SiteZoomStore.host(for: nil) == nil)
    }
}
