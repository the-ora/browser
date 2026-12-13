import Foundation

/// The value of `Notification.permission` in the page.
enum WebNotificationPermission: String {
    case granted
    case denied
    case `default`
}

/// Decides what a site may do with notifications (the-ora/browser#183).
/// Kept free of UI and system calls so the rules can be unit tested.
enum WebNotificationPermissionPolicy {
    enum RequestOutcome: Equatable {
        case resolve(WebNotificationPermission)
        case prompt
    }

    /// The key a site's choice is stored under, or nil when the origin may not
    /// use notifications at all. Like other browsers, only secure contexts may:
    /// https, or http on the local machine for development.
    static func permissionHost(for origin: BrowserSecurityOrigin) -> String? {
        let host = origin.host.lowercased()
        guard !host.isEmpty else {
            return nil
        }

        switch origin.scheme.lowercased() {
        case "https":
            return host
        case "http":
            return ["localhost", "127.0.0.1", "::1", "[::1]"].contains(host) ? host : nil
        default:
            return nil
        }
    }

    static func pageState(
        stored: SitePermissionState,
        isPrivate: Bool,
        isSystemDenied: Bool
    ) -> WebNotificationPermission {
        // Private tabs never notify: a notification would outlive the session
        // in Notification Center.
        if isPrivate {
            return .denied
        }

        switch stored {
        case .ask:
            return .default
        case .deny:
            return .denied
        case .allow:
            return isSystemDenied ? .denied : .granted
        }
    }

    static func requestOutcome(
        stored: SitePermissionState,
        isPrivate: Bool,
        isActiveTab: Bool,
        isSystemDenied: Bool
    ) -> RequestOutcome {
        let state = pageState(stored: stored, isPrivate: isPrivate, isSystemDenied: isSystemDenied)
        guard state == .default else {
            return .resolve(state)
        }
        // A prompt nobody can answer is pointless when macOS blocks Ora anyway.
        if isSystemDenied {
            return .resolve(.denied)
        }
        // Only the tab the user is looking at may ask, so background tabs
        // can't pop dialogs; they can ask again once the user is there.
        if !isActiveTab {
            return .resolve(.default)
        }
        return .prompt
    }

    static func canShow(stored: SitePermissionState, isPrivate: Bool) -> Bool {
        !isPrivate && stored == .allow
    }
}
