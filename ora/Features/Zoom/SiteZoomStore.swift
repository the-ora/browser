import CoreGraphics
import Foundation

/// Saves the page zoom of each site, keyed by host.
final class SiteZoomStore {
    static let shared = SiteZoomStore(defaults: .standard)

    private let defaults: UserDefaults
    private let key = "zoom.sites"

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// Returns the lowercased host of the URL without a leading "www.".
    static func host(for url: URL?) -> String? {
        guard let host = url?.host?.lowercased(), !host.isEmpty else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    /// Returns the saved zoom of the host, or 100%.
    func zoom(for host: String?) -> CGFloat {
        guard let host, let zoom = levels[host] else { return ZoomLevels.actualSize }
        return CGFloat(zoom)
    }

    /// Saves the zoom of the host; 100% removes the entry.
    func setZoom(_ zoom: CGFloat, for host: String?) {
        guard let host else { return }
        var updated = levels
        updated[host] = ZoomLevels.isActualSize(zoom) ? nil : Double(zoom)
        defaults.set(updated, forKey: key)
    }

    private var levels: [String: Double] {
        defaults.dictionary(forKey: key) as? [String: Double] ?? [:]
    }
}
