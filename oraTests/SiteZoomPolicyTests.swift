import Foundation
@testable import Ora
import Testing

struct SiteZoomPolicyTests {
    @Test func zoomIsSavedUnderTheCommittedHostNotThePendingURL() {
        let pending = URL(string: "https://pending.example.com/page")
        let host = SiteZoomPolicy.hostToSave(zoomHost: "committed.example.com", fallbackURL: pending, isBlocked: false)
        #expect(host == "committed.example.com")
    }

    @Test func aTabWithoutACommittedHostUsesItsURL() {
        let url = URL(string: "https://www.example.com/page")
        #expect(SiteZoomPolicy.hostToSave(zoomHost: nil, fallbackURL: url, isBlocked: false) == "example.com")
    }

    @Test func blockedZoomSavesNothing() {
        let host = SiteZoomPolicy.hostToSave(
            zoomHost: "example.com",
            fallbackURL: URL(string: "https://example.com"),
            isBlocked: true
        )
        #expect(host == nil)
    }

    @Test func aDifferentPageZoomGetsTheSavedZoom() {
        #expect(SiteZoomPolicy.zoomToApply(pageZoom: 1.0, savedZoom: 1.25) == 1.25)
    }

    @Test func anEqualPageZoomIsLeftAlone() {
        #expect(SiteZoomPolicy.zoomToApply(pageZoom: 1.25, savedZoom: 1.25) == nil)
    }
}
