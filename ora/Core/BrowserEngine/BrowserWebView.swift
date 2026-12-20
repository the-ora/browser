import AppKit
import WebKit

/// The web view behind a `BrowserPage`.
///
/// Recently used tabs stay attached, at opacity 0, under the active tab's
/// page (see `BrowserWebContentView`). AppKit still delivers mouse moves,
/// enter/exit and cursor updates to them through their tracking areas, so a
/// hidden page would show its link tooltips (the-ora/browser#173) and fight
/// the visible page over the cursor (the-ora/browser#245). While
/// `receivesPointerEvents` is false the view ignores those events and has no
/// tooltips.
final class BrowserWebView: WKWebView {
    var receivesPointerEvents = true {
        didSet {
            guard receivesPointerEvents != oldValue else { return }
            if !receivesPointerEvents {
                removeAllToolTips()
            }
        }
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        receivesPointerEvents ? super.hitTest(point) : nil
    }

    override func mouseMoved(with event: NSEvent) {
        guard receivesPointerEvents else { return }
        super.mouseMoved(with: event)
    }

    override func mouseEntered(with event: NSEvent) {
        guard receivesPointerEvents else { return }
        super.mouseEntered(with: event)
    }

    override func mouseExited(with event: NSEvent) {
        guard receivesPointerEvents else { return }
        super.mouseExited(with: event)
    }

    override func cursorUpdate(with event: NSEvent) {
        guard receivesPointerEvents else { return }
        super.cursorUpdate(with: event)
    }

    override func addToolTip(
        _ rect: NSRect,
        owner: Any,
        userData data: UnsafeMutableRawPointer?
    ) -> NSView.ToolTipTag {
        // WebKit can still report a tooltip that the page computed just
        // before it was sent to the back; a hidden page must not register it.
        guard receivesPointerEvents else { return 0 }
        return super.addToolTip(rect, owner: owner, userData: data)
    }
}
