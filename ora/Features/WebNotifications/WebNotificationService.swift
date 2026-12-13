import AppKit
import Foundation
import os
import UserNotifications

private let logger = Logger(subsystem: "com.orabrowser.ora", category: "WebNotifications")

/// Asks the window that owns a tab to confirm a site's notification request.
/// Posted with `.webNotificationPermissionRequested`; the window that shows it
/// calls `resolve`. If nobody does (the window went away), the request ends as
/// dismissed when this is released, so the page's promise still settles.
final class WebNotificationPermissionPrompt {
    let host: String
    private var completion: ((Bool?) -> Void)?

    init(host: String, completion: @escaping (Bool?) -> Void) {
        self.host = host
        self.completion = completion
    }

    /// `nil` means the prompt went away without an answer.
    func resolve(_ allowed: Bool?) {
        let completion = completion
        self.completion = nil
        completion?(allowed)
    }

    deinit {
        completion?(nil)
    }
}

/// Bridges the injected `window.Notification` shim to macOS notifications
/// (the-ora/browser#183). WKWebView has no public API for web notifications,
/// so pages talk to this through the `oraNotifications` script message.
@MainActor
final class WebNotificationService: NSObject {
    static let shared = WebNotificationService()

    private static let maxIconBytes = 1_000_000

    private var center: UNUserNotificationCenter {
        UNUserNotificationCenter.current()
    }

    /// Tabs that showed a notification, so a click can bring them back.
    /// Weak: closing the tab must not be held up by a notification.
    private var tabs: [UUID: WeakTab] = [:]
    /// Pages waiting on an open prompt for their host, so concurrent requests
    /// share one dialog.
    private var pendingPrompts: [String: [(WebNotificationPermission) -> Void]] = [:]

    private lazy var iconSession = URLSession(configuration: .ephemeral)

    /// Only sets the delegate, so clicks are routed to Ora; it does not ask
    /// for authorization, which happens when a site first asks.
    func install() {
        center.delegate = self
    }

    func handle(
        _ message: BrowserScriptMessage,
        from tab: Tab,
        reply: @escaping (Any?, String?) -> Void
    ) {
        guard let request = WebNotificationRequest(body: message.body),
              let host = WebNotificationPermissionPolicy.permissionHost(for: message.origin)
        else {
            reply(nil, "Invalid notification request")
            return
        }

        Task {
            switch request {
            case .permissionState:
                let state = await pageState(host: host, isPrivate: tab.isPrivate)
                reply(state.rawValue, nil)
            case .requestPermission:
                let state = await requestPermission(host: host, tab: tab)
                reply(state.rawValue, nil)
            case let .show(content):
                let shown = await show(content, host: host, tab: tab)
                reply(shown, nil)
            case let .close(reference):
                let identifier = reference.systemIdentifier(host: host, tabID: tab.id)
                center.removeDeliveredNotifications(withIdentifiers: [identifier])
                center.removePendingNotificationRequests(withIdentifiers: [identifier])
                reply(true, nil)
            }
        }
    }

    // MARK: - Permission

    private func pageState(host: String, isPrivate: Bool) async -> WebNotificationPermission {
        await WebNotificationPermissionPolicy.pageState(
            stored: SettingsStore.shared.notificationPermission(for: host),
            isPrivate: isPrivate,
            isSystemDenied: isSystemDenied()
        )
    }

    private func requestPermission(host: String, tab: Tab) async -> WebNotificationPermission {
        let outcome = await WebNotificationPermissionPolicy.requestOutcome(
            stored: SettingsStore.shared.notificationPermission(for: host),
            isPrivate: tab.isPrivate,
            isActiveTab: tab.tabManager?.activeTab === tab,
            isSystemDenied: isSystemDenied()
        )

        switch outcome {
        case let .resolve(state):
            return state
        case .prompt:
            return await withCheckedContinuation { continuation in
                promptUser(host: host, tabManager: tab.tabManager) { state in
                    continuation.resume(returning: state)
                }
            }
        }
    }

    private func promptUser(
        host: String,
        tabManager: TabManager?,
        completion: @escaping (WebNotificationPermission) -> Void
    ) {
        if pendingPrompts[host] != nil {
            pendingPrompts[host]?.append(completion)
            return
        }
        pendingPrompts[host] = [completion]

        let prompt = WebNotificationPermissionPrompt(host: host) { [weak self] allowed in
            Task { @MainActor in
                await self?.finishPrompt(host: host, allowed: allowed)
            }
        }
        NotificationCenter.default.post(
            name: .webNotificationPermissionRequested,
            object: tabManager,
            userInfo: ["prompt": prompt]
        )
    }

    private func finishPrompt(host: String, allowed: Bool?) async {
        let state: WebNotificationPermission
        switch allowed {
        case true?:
            SettingsStore.shared.setNotificationPermission(.allow, for: host)
            // macOS is asked only now, once the user has said yes to a site.
            state = await ensureSystemAuthorization() ? .granted : .denied
        case false?:
            SettingsStore.shared.setNotificationPermission(.deny, for: host)
            state = .denied
        case nil:
            state = .default
        }

        let waiting = pendingPrompts.removeValue(forKey: host) ?? []
        for completion in waiting {
            completion(state)
        }
    }

    private func isSystemDenied() async -> Bool {
        await center.notificationSettings().authorizationStatus == .denied
    }

    private func ensureSystemAuthorization() async -> Bool {
        switch await center.notificationSettings().authorizationStatus {
        case .authorized, .provisional:
            return true
        case .notDetermined:
            do {
                return try await center.requestAuthorization(options: [.alert, .sound])
            } catch {
                logger.error("Notification authorization failed: \(error.localizedDescription)")
                return false
            }
        default:
            return false
        }
    }

    // MARK: - Showing

    private func show(_ content: WebNotificationContent, host: String, tab: Tab) async -> Bool {
        let stored = SettingsStore.shared.notificationPermission(for: host)
        guard WebNotificationPermissionPolicy.canShow(stored: stored, isPrivate: tab.isPrivate),
              await ensureSystemAuthorization()
        else {
            return false
        }

        let target = WebNotificationTarget(tabID: tab.id, notificationID: content.reference.id)
        let notification = UNMutableNotificationContent()
        notification.title = content.title
        // The site is always shown, so a page can't pass itself off as another.
        notification.subtitle = host
        notification.body = content.body
        notification.threadIdentifier = host
        notification.userInfo = target.userInfo
        notification.sound = content.isSilent ? nil : .default
        if let iconURL = content.iconURL, let attachment = await iconAttachment(from: iconURL) {
            notification.attachments = [attachment]
        }

        let request = UNNotificationRequest(
            identifier: content.reference.systemIdentifier(host: host, tabID: tab.id),
            content: notification,
            trigger: nil
        )
        do {
            try await center.add(request)
        } catch {
            logger.error("Failed to show web notification: \(error.localizedDescription)")
            return false
        }

        tabs = tabs.filter { $0.value.tab != nil }
        tabs[tab.id] = WeakTab(tab: tab)
        return true
    }

    private func iconAttachment(from url: URL) async -> UNNotificationAttachment? {
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 5)
        guard let (data, response) = try? await iconSession.data(for: request),
              data.count <= Self.maxIconBytes,
              let fileExtension = Self.iconFileExtension(forMIMEType: response.mimeType)
        else {
            return nil
        }

        let fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("ora-notification-\(UUID().uuidString)")
            .appendingPathExtension(fileExtension)
        do {
            try data.write(to: fileURL)
            // Moves the file into the notification store.
            return try UNNotificationAttachment(identifier: "icon", url: fileURL)
        } catch {
            logger.error("Failed to attach notification icon: \(error.localizedDescription)")
            try? FileManager.default.removeItem(at: fileURL)
            return nil
        }
    }

    /// Image types macOS can attach to a notification.
    static func iconFileExtension(forMIMEType mimeType: String?) -> String? {
        switch mimeType?.lowercased() {
        case "image/png":
            "png"
        case "image/jpeg", "image/jpg":
            "jpg"
        case "image/gif":
            "gif"
        default:
            nil
        }
    }

    // MARK: - Clicks

    private func handleClick(on target: WebNotificationTarget) {
        NSApp.activate()

        guard let tab = tabs[target.tabID]?.tab else {
            return
        }
        NotificationCenter.default.post(
            name: .focusWebNotificationTab,
            object: tab.tabManager,
            userInfo: ["tabId": tab.id]
        )
        // The id was validated as letters, digits and dashes, so it is safe to inline.
        tab.evaluateJavaScript(
            "window.__oraNotifications && window.__oraNotifications.dispatch('\(target.notificationID)', 'click');"
        )
    }
}

extension WebNotificationService: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        // Show site notifications while Ora is frontmost too, as other browsers do.
        completionHandler([.banner, .list, .sound])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let target = WebNotificationTarget(userInfo: response.notification.request.content.userInfo)
        let isDefaultAction = response.actionIdentifier == UNNotificationDefaultActionIdentifier
        Task { @MainActor in
            if isDefaultAction, let target {
                WebNotificationService.shared.handleClick(on: target)
            }
            completionHandler()
        }
    }
}

private struct WeakTab {
    weak var tab: Tab?
}
