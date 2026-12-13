import AppKit
import Foundation

/// The parts of `WKWindowFeatures` that decide how a page-opened window is shown.
/// Kept as plain values so the decision and sizing logic can be unit tested.
struct BrowserWindowFeatures: Equatable {
    /// Distance from the left edge of the screen.
    var left: Double?
    /// Distance from the top edge of the screen.
    var top: Double?
    var width: Double?
    var height: Double?
    var toolbarsVisible: Bool?
    var menuBarVisible: Bool?

    static let none = BrowserWindowFeatures()
}

/// Where a window requested by a page (`window.open`, `target=_blank`) should go.
enum BrowserPopupDisposition: Equatable {
    /// Open the URL in a regular tab. The new page has no `window.opener`.
    case newTab
    /// Host the page in a small popup window backed by the web view WebKit asked for,
    /// so `window.opener`, `postMessage` and `window.close()` keep working.
    case popupWindow
}

enum BrowserPopupPolicy {
    /// Sign-in and payment flows open real popups (`window.open(url, name, "width=…,height=…")`)
    /// and talk back to their opener, so those get a popup window. Plain `target=_blank`
    /// links and featureless `window.open` calls keep opening a tab (the-ora/browser#172).
    static func disposition(
        features: BrowserWindowFeatures,
        isLinkActivation: Bool,
        modifierFlags: NSEvent.ModifierFlags
    ) -> BrowserPopupDisposition {
        // The user explicitly asked for a tab.
        if modifierFlags.contains(.command) {
            return .newTab
        }

        if isLinkActivation {
            return .newTab
        }

        if features.width != nil || features.height != nil {
            return .popupWindow
        }

        // WebKit reports bars as hidden when a features string was given without them
        // (e.g. `window.open(url, name, "popup")`), which is how pages ask for a popup.
        if features.toolbarsVisible == false || features.menuBarVisible == false {
            return .popupWindow
        }

        return .newTab
    }
}

enum BrowserPopupLayout {
    static let defaultContentSize = CGSize(width: 500, height: 600)
    static let minimumContentSize = CGSize(width: 260, height: 200)

    /// The popup window frame in screen coordinates.
    ///
    /// `features` sizes describe the web content, so `chromeHeight` (title bar and
    /// the popup's address strip) is added on top. Positions from the page are
    /// relative to the top-left of the screen, like in other browsers. The result
    /// always fits inside `visibleFrame` so a page cannot push the popup off screen.
    static func windowFrame(
        features: BrowserWindowFeatures,
        chromeHeight: CGFloat,
        visibleFrame: CGRect,
        parentFrame: CGRect?
    ) -> CGRect {
        let maxContentHeight = max(visibleFrame.height - chromeHeight, 0)
        let width = clamp(
            features.width.map { CGFloat($0) } ?? defaultContentSize.width,
            min: min(minimumContentSize.width, visibleFrame.width),
            max: visibleFrame.width
        )
        let contentHeight = clamp(
            features.height.map { CGFloat($0) } ?? defaultContentSize.height,
            min: min(minimumContentSize.height, maxContentHeight),
            max: maxContentHeight
        )
        let height = contentHeight + chromeHeight

        let anchor = parentFrame ?? visibleFrame
        var origin: CGPoint = if let left = features.left, let top = features.top {
            CGPoint(
                x: visibleFrame.minX + CGFloat(left),
                y: visibleFrame.maxY - CGFloat(top) - height
            )
        } else {
            CGPoint(x: anchor.midX - width / 2, y: anchor.midY - height / 2)
        }

        origin.x = clamp(origin.x, min: visibleFrame.minX, max: visibleFrame.maxX - width)
        origin.y = clamp(origin.y, min: visibleFrame.minY, max: visibleFrame.maxY - height)
        return CGRect(origin: origin, size: CGSize(width: width, height: height))
    }

    private static func clamp(_ value: CGFloat, min lower: CGFloat, max upper: CGFloat) -> CGFloat {
        Swift.min(Swift.max(value, lower), Swift.max(upper, lower))
    }
}

/// What the popup's address strip shows. Popups often host sign-in pages, so the
/// user should always see which site they are typing into and whether it is secure.
struct BrowserPopupAddress: Equatable {
    let text: String
    let isSecure: Bool

    init(url: URL?) {
        guard let url else {
            text = ""
            isSecure = false
            return
        }

        isSecure = url.scheme?.lowercased() == "https"
        text = if let host = url.host, !host.isEmpty {
            host
        } else {
            url.absoluteString
        }
    }
}
