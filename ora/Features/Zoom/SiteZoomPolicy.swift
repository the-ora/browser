import CoreGraphics
import Foundation

/// The rules that decide where a zoom change is saved and when a page needs another zoom.
enum SiteZoomPolicy {
    private static let tolerance: CGFloat = 0.001

    /// Returns the site to save a zoom change under, or nil while the zoom is blocked or the page has no site.
    static func hostToSave(zoomHost: String?, fallbackURL: URL?, isBlocked: Bool) -> String? {
        guard !isBlocked else { return nil }
        return zoomHost ?? SiteZoomStore.host(for: fallbackURL)
    }

    /// Returns the saved zoom when the page shows a different zoom, or nil when the page already matches.
    static func zoomToApply(pageZoom: CGFloat, savedZoom: CGFloat) -> CGFloat? {
        abs(pageZoom - savedZoom) > tolerance ? savedZoom : nil
    }
}
