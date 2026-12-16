import CoreGraphics
import Foundation
@testable import Ora
import Testing

struct ResponsiveModeTests {
    @Test func presetsHaveThePortraitSizesInCSSPixels() {
        let sizes = DevicePreset.allCases.map { "\($0.toolName) \($0.portraitSize.text)" }
        #expect(sizes == [
            "iphone-se 375x667", "iphone 390x844", "iphone-pro-max 440x956", "ipad-mini 744x1133",
            "ipad 820x1180", "ipad-pro-13 1032x1376", "responsive 800x600"
        ])
    }

    @Test func phonesAndTabletsSendMobileUserAgentsAndResponsiveKeepsTheDesktopOne() {
        #expect(DevicePreset.iPhoneSE.userAgent?.contains("iPhone OS 18_7") == true)
        #expect(DevicePreset.iPhoneProMax.userAgent == DevicePreset.iPhoneUserAgent)
        #expect(DevicePreset.iPadMini.userAgent?.contains("iPad; CPU OS 18_7") == true)
        #expect(DevicePreset.responsive.userAgent == nil)
        #expect(DevicePreset.allCases.filter(\.hasCustomSize) == [.responsive])
    }

    @Test func rotateSwapsTheViewportAndRotatingTwiceRestoresIt() {
        let mode = ResponsiveMode.preset(.iPad)
        #expect(mode.rotated().viewportSize == DeviceSize(width: 1180, height: 820))
        #expect(mode.rotated().label == "ipad 1180x820")
        #expect(mode.rotated().rotated() == mode)
    }

    @Test func viewportSizeIsKeptInRangeAndStoredInPortrait() {
        let landscape = ResponsiveMode.preset(.responsive).rotated()
        let resized = landscape.withViewportSize(DeviceSize(width: 1280, height: 100))
        #expect(resized.viewportSize == DeviceSize(width: 1280, height: 200))
        #expect(resized.portraitSize == DeviceSize(width: 200, height: 1280))
        #expect(ResponsiveMode.preset(.responsive).withViewportSize(DeviceSize(width: 9000, height: 640))
            .viewportSize == DeviceSize(width: 4000, height: 640))
    }

    @Test func switchingPresetsKeepsTheOrientationAndDropsAPresetsCustomSize() {
        let phone = ResponsiveMode(preset: .iPhone, customSize: DeviceSize(width: 400, height: 900))
        #expect(phone.rotated().switched(to: .iPad).viewportSize == DeviceSize(width: 1180, height: 820))
        #expect(phone.switched(to: .responsive).viewportSize == DeviceSize(width: 800, height: 600))
        let custom = ResponsiveMode.preset(.responsive).withViewportSize(DeviceSize(width: 1024, height: 700))
        #expect(custom.switched(to: .responsive) == custom)
    }

    @Test func fitScaleShrinksToTheContentAreaButNeverEnlarges() {
        let phone = DevicePreset.iPhone.portraitSize
        #expect(ResponsiveLayout.fitScale(viewport: phone, content: CGSize(width: 1200, height: 1000)) == 1)
        let half = ResponsiveLayout.fitScale(viewport: phone, content: CGSize(width: 1200, height: 422 + 48))
        #expect(abs(half - 0.5) < 0.0001)
        #expect(ResponsiveLayout.fitScale(viewport: phone, content: CGSize(width: 10, height: 10)) == 0.1)
    }

    @Test func fitAtFullSizeUsesTheViewportAsTheFrame() {
        let viewport = DeviceSize(width: 390, height: 844)
        let fit = ResponsiveLayout.fit(viewport: viewport, content: CGSize(width: 900, height: 900))
        #expect(fit == DeviceFit(frameSize: CGSize(width: 390, height: 844), zoom: 1))
        #expect(fit.percent == 100)
    }

    @Test func fitGivesExactlyTheViewportForEveryPresetAndManyContentSizes() {
        let extremes = [
            DeviceSize(width: 200, height: 4000),
            DeviceSize(width: 4000, height: 200),
            DeviceSize(width: 1281, height: 719)
        ]
        let viewports = DevicePreset.allCases.flatMap { [$0.portraitSize, $0.portraitSize.swapped] } + extremes
        for viewport in viewports {
            for height in stride(from: 300, through: 1400, by: 37) {
                for width in [480, 777, 1100] {
                    let content = CGSize(width: width, height: height)
                    let fit = ResponsiveLayout.fit(viewport: viewport, content: content)
                    #expect(fit.cssViewport == viewport, "\(viewport.text) in \(width)x\(height)")
                    #expect(fit.frameSize.width == fit.frameSize.width.rounded())
                    #expect(fit.frameSize.height == fit.frameSize.height.rounded())
                    let scale = ResponsiveLayout.fitScale(viewport: viewport, content: content)
                    #expect(fit.zoom <= scale + 0.0001)
                    #expect(fit.zoom > scale - 0.02 || scale <= ResponsiveLayout.minimumZoom)
                }
            }
        }
    }

    @Test func centredFrameSitsInTheMiddleOnWholePoints() {
        let frame = ResponsiveLayout.centredFrame(CGSize(width: 241, height: 523), in: CGSize(width: 800, height: 600))
        #expect(frame == CGRect(x: 279, y: 38, width: 241, height: 523))
    }

    @MainActor @Test func forgetClearsEveryTableOfATab() {
        let store = ResponsiveModeStore.shared
        let tabID = UUID()
        let page = makeStorePage()
        store.set(.preset(.iPhone), tabID: tabID, page: page)
        store.didLayout(
            tabID: tabID, page: page, mode: .preset(.iPhone),
            fit: DeviceFit(frameSize: CGSize(width: 390, height: 844), zoom: 1), frameSize: CGSize(width: 390, height: 844)
        )
        #expect(store.mode(for: tabID) != nil)
        #expect(store.fit(for: tabID) != nil)
        store.forget(tabID: tabID)
        #expect(store.mode(for: tabID) == nil)
        #expect(store.fit(for: tabID) == nil)
        #expect(store.keptEntryCount(for: tabID) == 0)
    }

    @MainActor @Test func aLayoutOfATabOutsideTheModeIsNotKept() {
        let store = ResponsiveModeStore.shared
        let tabID = UUID()
        let page = makeStorePage()
        store.didLayout(tabID: tabID, page: page, mode: nil, fit: nil, frameSize: CGSize(width: 800, height: 600))
        #expect(store.keptEntryCount(for: tabID) == 0)
    }

    @MainActor @Test func theLayoutIsDroppedOnceTheSwitchToOffIsApplied() async {
        let store = ResponsiveModeStore.shared
        let tabID = UUID()
        let page = makeStorePage()
        let size = CGSize(width: 800, height: 600)
        store.set(.preset(.responsive), tabID: tabID, page: page)
        let fit = DeviceFit(frameSize: size, zoom: 1)
        store.didLayout(tabID: tabID, page: page, mode: .preset(.responsive), fit: fit, frameSize: size)
        store.set(nil, tabID: tabID, page: page)
        store.didLayout(tabID: tabID, page: page, mode: nil, fit: nil, frameSize: page.frameSize)
        #expect(await store.waitUntilApplied(tabID: tabID, page: page))
        #expect(store.keptEntryCount(for: tabID) == 0)
    }

    @MainActor @Test func aFastOnThenOffKeepsOneWaitingReloadForTheTab() async throws {
        let store = ResponsiveModeStore.shared
        let tabID = UUID()
        let page = makeStorePage()
        page.load(URLRequest(url: URL(string: "data:text/html,<p>x</p>")!))
        for _ in 0 ..< 250 where page.currentURL == nil {
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        try #require(page.currentURL != nil)
        store.change(to: .preset(.iPhone), tabID: tabID, page: page)
        store.change(to: nil, tabID: tabID, page: page)
        #expect(store.pendingReloadCount(for: tabID) == 1)
        store.forget(tabID: tabID)
        #expect(store.pendingReloadCount(for: tabID) == 0)
    }

    // Creates a private page for the store tests.
    @MainActor
    private func makeStorePage() -> BrowserPage {
        let profile = BrowserEngine.shared.makeProfile(identifier: UUID(), isPrivate: true)
        let privacy = SpacePrivacySettings(blockFingerprinting: false, adBlocking: false)
        let configuration = BrowserPageConfiguration.oraDefault(userScripts: [], privacySettings: privacy)
        return BrowserEngine.shared.makePage(profile: profile, configuration: configuration, delegate: nil)
    }
}
