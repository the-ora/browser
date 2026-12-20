import Foundation

/// Device capabilities a site can ask for (the-ora/browser#170).
/// WKWebView on macOS only exposes a public hook for camera and microphone,
/// so geolocation and notifications are not modelled here.
enum SitePermissionKind: String, CaseIterable, Codable, Hashable {
    case camera
    case microphone

    var displayName: String {
        switch self {
        case .camera: return "Camera"
        case .microphone: return "Microphone"
        }
    }
}

enum SitePermissionDecision: String, Codable, Hashable {
    case allow
    case deny
}

/// One permission request coming from a web page.
struct SitePermissionRequest: Equatable {
    let kinds: Set<SitePermissionKind>
    /// Serialized origin of the frame that asked; `nil` for origins that cannot be
    /// remembered (file:, about:, opaque origins).
    let origin: String?
    /// Host shown to the user, e.g. "meet.example.com".
    let displayHost: String
    /// Host of the top-level page when the request comes from a cross-origin iframe.
    let embeddingHost: String?
}

/// What the user answered in the prompt.
struct SitePermissionPromptResult: Equatable {
    let decision: SitePermissionDecision
    let remember: Bool
}

typealias SitePermissionPrompter = (
    _ request: SitePermissionRequest,
    _ allowsRemembering: Bool,
    _ completion: @escaping (SitePermissionPromptResult) -> Void
) -> Void

protocol SitePermissionStorage: AnyObject {
    var sitePermissions: [String: SitePermissionSettings] { get set }
}

extension SettingsStore: SitePermissionStorage {}

/// Looks up, asks for and remembers per-origin permission decisions.
struct SitePermissionPolicy {
    let storage: SitePermissionStorage

    /// Serializes a security origin as `scheme://host[:port]`, dropping the port when it
    /// is the scheme default. Decisions are keyed by the *requesting* frame's origin, the
    /// same way the web platform scopes permissions: an embedded meeting widget gets its
    /// own entry instead of inheriting (or granting) the top page's decision.
    static func originKey(scheme: String, host: String, port: Int) -> String? {
        let scheme = scheme.lowercased()
        let host = host.lowercased()
        guard scheme == "http" || scheme == "https", !host.isEmpty else {
            return nil
        }

        let formattedHost = host.contains(":") && !host.hasPrefix("[") ? "[\(host)]" : host
        let defaultPort = scheme == "https" ? 443 : 80
        // WebKit reports 0 when the URL uses the scheme's default port.
        if port == 0 || port == defaultPort {
            return "\(scheme)://\(formattedHost)"
        }
        return "\(scheme)://\(formattedHost):\(port)"
    }

    /// The remembered decision covering every requested kind, or `nil` when the user
    /// has to be asked. A single denied kind denies the whole request.
    func storedDecision(for kinds: Set<SitePermissionKind>, origin: String) -> SitePermissionDecision? {
        guard !kinds.isEmpty, let settings = storage.sitePermissions[origin] else {
            return nil
        }

        let decisions = kinds.map { settings.decision(for: $0) }
        if decisions.contains(.deny) {
            return .deny
        }
        if decisions.allSatisfy({ $0 == .allow }) {
            return .allow
        }
        return nil
    }

    func remember(_ decision: SitePermissionDecision, for kinds: Set<SitePermissionKind>, origin: String) {
        var settings = storage.sitePermissions[origin] ?? SitePermissionSettings(origin: origin)
        for kind in kinds {
            settings.setDecision(decision, for: kind)
        }
        storage.sitePermissions[origin] = settings
    }

    func reset(origin: String) {
        storage.sitePermissions.removeValue(forKey: origin)
    }

    /// Resolves a request: remembered decision first, otherwise the prompt.
    /// Private windows neither read nor write remembered decisions, so nothing about a
    /// private session ends up on disk and normal-window grants don't leak into it.
    /// Without a prompter (no window to show it in) the request is denied.
    func resolve(
        _ request: SitePermissionRequest,
        isPrivate: Bool,
        prompt: SitePermissionPrompter?,
        completion: @escaping (SitePermissionDecision) -> Void
    ) {
        let rememberableOrigin = isPrivate ? nil : request.origin

        if let origin = rememberableOrigin,
           let decision = storedDecision(for: request.kinds, origin: origin)
        {
            completion(decision)
            return
        }

        guard let prompt, !request.kinds.isEmpty else {
            completion(.deny)
            return
        }

        prompt(request, rememberableOrigin != nil) { result in
            if result.remember, let origin = rememberableOrigin {
                remember(result.decision, for: request.kinds, origin: origin)
            }
            completion(result.decision)
        }
    }
}
