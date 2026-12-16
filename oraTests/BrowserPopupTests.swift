import AppKit
@testable import Ora
import Testing

struct BrowserPopupPolicyTests {
    private func disposition(
        _ features: BrowserWindowFeatures,
        isLinkActivation: Bool = false,
        modifierFlags: NSEvent.ModifierFlags = []
    ) -> BrowserPopupDisposition {
        BrowserPopupPolicy.disposition(
            features: features,
            isLinkActivation: isLinkActivation,
            modifierFlags: modifierFlags
        )
    }

    @Test func windowOpenWithASizeOpensAPopupWindow() {
        let features = BrowserWindowFeatures(width: 500, height: 600)
        #expect(disposition(features) == .popupWindow)
    }

    @Test func aSingleDimensionIsEnoughToAskForAPopup() {
        let features = BrowserWindowFeatures(height: 400)
        #expect(disposition(features) == .popupWindow)
    }

    @Test func hiddenBarsFromAFeaturesStringOpenAPopupWindow() {
        let features = BrowserWindowFeatures(toolbarsVisible: false, menuBarVisible: false)
        #expect(disposition(features) == .popupWindow)
    }

    @Test func windowOpenWithoutFeaturesKeepsOpeningATab() {
        #expect(disposition(.none) == .newTab)
    }

    @Test func targetBlankLinksKeepOpeningATab() {
        let features = BrowserWindowFeatures(width: 500, height: 600)
        #expect(disposition(.none, isLinkActivation: true) == .newTab)
        #expect(disposition(features, isLinkActivation: true) == .newTab)
    }

    @Test func commandClickAlwaysOpensATab() {
        let features = BrowserWindowFeatures(width: 500, height: 600)
        #expect(disposition(features, modifierFlags: .command) == .newTab)
    }
}

struct BrowserPopupLayoutTests {
    private let screen = CGRect(x: 0, y: 0, width: 1440, height: 875)
    private let chrome: CGFloat = 56

    @Test func usesTheRequestedContentSizePlusChrome() {
        let frame = BrowserPopupLayout.windowFrame(
            features: BrowserWindowFeatures(width: 480, height: 640),
            chromeHeight: chrome,
            visibleFrame: screen,
            parentFrame: nil
        )
        #expect(frame.size == CGSize(width: 480, height: 640 + chrome))
    }

    @Test func fallsBackToADefaultSizeCenteredOnTheParentWindow() {
        let parent = CGRect(x: 100, y: 100, width: 1000, height: 700)
        let frame = BrowserPopupLayout.windowFrame(
            features: .none,
            chromeHeight: chrome,
            visibleFrame: screen,
            parentFrame: parent
        )
        #expect(frame.width == BrowserPopupLayout.defaultContentSize.width)
        #expect(frame.height == BrowserPopupLayout.defaultContentSize.height + chrome)
        #expect(frame.midX == parent.midX)
        #expect(frame.midY == parent.midY)
    }

    @Test func clampsOversizedRequestsToTheScreen() {
        let frame = BrowserPopupLayout.windowFrame(
            features: BrowserWindowFeatures(width: 5000, height: 5000),
            chromeHeight: chrome,
            visibleFrame: screen,
            parentFrame: nil
        )
        #expect(frame == screen)
    }

    @Test func enforcesAMinimumSize() {
        let frame = BrowserPopupLayout.windowFrame(
            features: BrowserWindowFeatures(width: 1, height: 1),
            chromeHeight: chrome,
            visibleFrame: screen,
            parentFrame: nil
        )
        #expect(frame.width == BrowserPopupLayout.minimumContentSize.width)
        #expect(frame.height == BrowserPopupLayout.minimumContentSize.height + chrome)
    }

    @Test func positionsFromTheTopLeftOfTheScreen() {
        let visible = CGRect(x: 0, y: 25, width: 1440, height: 850)
        let frame = BrowserPopupLayout.windowFrame(
            features: BrowserWindowFeatures(left: 100, top: 50, width: 400, height: 300),
            chromeHeight: chrome,
            visibleFrame: visible,
            parentFrame: nil
        )
        #expect(frame.minX == 100)
        #expect(frame.maxY == visible.maxY - 50)
    }

    @Test func keepsPagePositionedPopupsOnScreen() {
        let frame = BrowserPopupLayout.windowFrame(
            features: BrowserWindowFeatures(left: -400, top: 10000, width: 400, height: 300),
            chromeHeight: chrome,
            visibleFrame: screen,
            parentFrame: nil
        )
        #expect(screen.contains(frame))
        #expect(frame.minX == screen.minX)
        #expect(frame.minY == screen.minY)
    }

    @Test func keepsPopupsCenteredOnAnOffscreenParentOnScreen() {
        let frame = BrowserPopupLayout.windowFrame(
            features: .none,
            chromeHeight: chrome,
            visibleFrame: screen,
            parentFrame: CGRect(x: 1300, y: 800, width: 400, height: 300)
        )
        #expect(screen.contains(frame))
    }

    @Test func handlesScreensWithAnOffsetOrigin() {
        let secondScreen = CGRect(x: -1920, y: 0, width: 1920, height: 1055)
        let frame = BrowserPopupLayout.windowFrame(
            features: BrowserWindowFeatures(left: 0, top: 0, width: 500, height: 600),
            chromeHeight: chrome,
            visibleFrame: secondScreen,
            parentFrame: nil
        )
        #expect(frame.minX == secondScreen.minX)
        #expect(frame.maxY == secondScreen.maxY)
    }
}

struct BrowserPopupAddressTests {
    @Test func showsTheHostAndMarksHTTPSAsSecure() {
        let address = BrowserPopupAddress(url: URL(string: "https://accounts.google.com/o/oauth2/auth?x=1"))
        #expect(address.text == "accounts.google.com")
        #expect(address.isSecure)
    }

    @Test func marksPlainHTTPAsInsecure() {
        let address = BrowserPopupAddress(url: URL(string: "http://example.com/login"))
        #expect(address.text == "example.com")
        #expect(!address.isSecure)
    }

    @Test func showsTheWholeURLWhenThereIsNoHost() {
        let address = BrowserPopupAddress(url: URL(string: "about:blank"))
        #expect(address.text == "about:blank")
        #expect(!address.isSecure)
    }

    @Test func isEmptyBeforeTheFirstNavigation() {
        let address = BrowserPopupAddress(url: nil)
        #expect(address.text.isEmpty)
        #expect(!address.isSecure)
    }
}
