import Foundation
@testable import Ora
import Testing

struct WebNotificationRequestTests {
    @Test func parsesPermissionMessages() {
        #expect(WebNotificationRequest(body: ["type": "permission"]) == .permissionState)
        #expect(WebNotificationRequest(body: ["type": "requestPermission"]) == .requestPermission)
    }

    @Test func parsesAShowMessage() throws {
        let request = WebNotificationRequest(body: [
            "type": "show",
            "id": "abc-123",
            "title": "New message",
            "body": "Hello",
            "tag": "chat",
            "icon": "https://example.com/icon.png",
            "silent": true
        ])

        guard case let .show(content) = request else {
            Issue.record("Expected a show request, got \(String(describing: request))")
            return
        }
        #expect(content.reference == WebNotificationReference(id: "abc-123", tag: "chat"))
        #expect(content.title == "New message")
        #expect(content.body == "Hello")
        #expect(content.iconURL == URL(string: "https://example.com/icon.png"))
        #expect(content.isSilent)
    }

    @Test func rejectsMalformedMessages() {
        #expect(WebNotificationRequest(body: nil) == nil)
        #expect(WebNotificationRequest(body: "{\"type\":\"permission\"}") == nil)
        #expect(WebNotificationRequest(body: ["type": "unknown"]) == nil)
        #expect(WebNotificationRequest(body: ["type": 42]) == nil)
        // A title is required, and must be a string.
        #expect(WebNotificationRequest(body: ["type": "show", "id": "a"]) == nil)
        #expect(WebNotificationRequest(body: ["type": "show", "id": "a", "title": 1]) == nil)
        #expect(WebNotificationRequest(body: ["type": "close"]) == nil)
    }

    @Test func rejectsIDsThatAreUnsafeToInlineInJavaScript() {
        #expect(WebNotificationReference(id: "a'); alert(1); ('", tag: "") == nil)
        #expect(WebNotificationReference(id: "", tag: "") == nil)
        #expect(WebNotificationReference(id: String(repeating: "a", count: 65), tag: "") == nil)
        #expect(WebNotificationReference(id: "é", tag: "") == nil)
        #expect(WebNotificationReference(id: "0f8fad5b-d9cb-469f-a165-70867728950e", tag: "") != nil)
    }

    @Test func limitsTextLengths() {
        let request = WebNotificationRequest(body: [
            "type": "show",
            "id": "a",
            "title": String(repeating: "t", count: 10000),
            "body": String(repeating: "b", count: 10000)
        ])

        guard case let .show(content) = request else {
            Issue.record("Expected a show request")
            return
        }
        #expect(content.title.count == WebNotificationRequest.maxTitleLength)
        #expect(content.body.count == WebNotificationRequest.maxBodyLength)
        #expect(WebNotificationReference(id: "a", tag: String(repeating: "x", count: 257)) == nil)
    }

    @Test func onlyKeepsHTTPSIcons() {
        func icon(_ value: Any) -> URL? {
            let request = WebNotificationRequest(body: ["type": "show", "id": "a", "title": "t", "icon": value])
            guard case let .show(content) = request else {
                return nil
            }
            return content.iconURL
        }

        #expect(icon("https://example.com/a.png") != nil)
        #expect(icon("http://example.com/a.png") == nil)
        #expect(icon("file:///etc/passwd") == nil)
        #expect(icon("data:image/png;base64,AAAA") == nil)
        #expect(icon(42) == nil)
    }

    @Test func tagsReplaceNotificationsPerSiteAndUntaggedOnesAreUnique() throws {
        let tab = UUID()
        let tagged = try #require(WebNotificationReference(id: "a", tag: "chat"))
        let sameTag = try #require(WebNotificationReference(id: "b", tag: "chat"))
        #expect(
            tagged.systemIdentifier(host: "example.com", tabID: tab)
                == sameTag.systemIdentifier(host: "example.com", tabID: UUID())
        )
        #expect(
            tagged.systemIdentifier(host: "example.com", tabID: tab)
                != tagged.systemIdentifier(host: "other.com", tabID: tab)
        )

        let first = try #require(WebNotificationReference(id: "a", tag: ""))
        let second = try #require(WebNotificationReference(id: "b", tag: ""))
        let firstID = first.systemIdentifier(host: "example.com", tabID: tab)
        #expect(firstID != second.systemIdentifier(host: "example.com", tabID: tab))
    }

    @Test func targetRoundTripsThroughUserInfo() {
        let target = WebNotificationTarget(tabID: UUID(), notificationID: "abc-1")
        #expect(WebNotificationTarget(userInfo: target.userInfo) == target)
        #expect(WebNotificationTarget(userInfo: [:]) == nil)
        #expect(WebNotificationTarget(userInfo: ["oraTabID": "nope", "oraNotificationID": "a"]) == nil)
        #expect(
            WebNotificationTarget(userInfo: ["oraTabID": UUID().uuidString, "oraNotificationID": "a'b"]) == nil
        )
    }

    @Test @MainActor func iconTypesMatchWhatMacOSCanAttach() {
        #expect(WebNotificationService.iconFileExtension(forMIMEType: "image/png") == "png")
        #expect(WebNotificationService.iconFileExtension(forMIMEType: "IMAGE/JPEG") == "jpg")
        #expect(WebNotificationService.iconFileExtension(forMIMEType: "image/svg+xml") == nil)
        #expect(WebNotificationService.iconFileExtension(forMIMEType: nil) == nil)
    }
}

struct WebNotificationPermissionPolicyTests {
    private func origin(_ scheme: String, _ host: String) -> BrowserSecurityOrigin {
        BrowserSecurityOrigin(scheme: scheme, host: host, port: 0)
    }

    @Test func onlySecureOriginsGetAPermissionHost() {
        #expect(WebNotificationPermissionPolicy.permissionHost(for: origin("https", "Example.com")) == "example.com")
        #expect(WebNotificationPermissionPolicy.permissionHost(for: origin("http", "localhost")) == "localhost")
        #expect(WebNotificationPermissionPolicy.permissionHost(for: origin("http", "127.0.0.1")) == "127.0.0.1")
        #expect(WebNotificationPermissionPolicy.permissionHost(for: origin("http", "example.com")) == nil)
        #expect(WebNotificationPermissionPolicy.permissionHost(for: origin("file", "")) == nil)
        #expect(WebNotificationPermissionPolicy.permissionHost(for: origin("https", "")) == nil)
        #expect(WebNotificationPermissionPolicy.permissionHost(for: origin("about", "blank")) == nil)
    }

    @Test func pageStateFollowsTheStoredChoice() {
        #expect(WebNotificationPermissionPolicy.pageState(stored: .ask, isPrivate: false, isSystemDenied: false)
            == .default)
        #expect(WebNotificationPermissionPolicy.pageState(stored: .allow, isPrivate: false, isSystemDenied: false)
            == .granted)
        #expect(WebNotificationPermissionPolicy.pageState(stored: .deny, isPrivate: false, isSystemDenied: false)
            == .denied)
    }

    @Test func privateTabsAreAlwaysDenied() {
        for stored in [SitePermissionState.ask, .allow, .deny] {
            #expect(WebNotificationPermissionPolicy.pageState(stored: stored, isPrivate: true, isSystemDenied: false)
                == .denied)
            #expect(
                WebNotificationPermissionPolicy.requestOutcome(
                    stored: stored, isPrivate: true, isActiveTab: true, isSystemDenied: false
                ) == .resolve(.denied)
            )
            #expect(!WebNotificationPermissionPolicy.canShow(stored: stored, isPrivate: true))
        }
    }

    @Test func allowedSitesAreDeniedWhenMacOSBlocksOra() {
        #expect(WebNotificationPermissionPolicy.pageState(stored: .allow, isPrivate: false, isSystemDenied: true)
            == .denied)
    }

    @Test func promptsOnlyUndecidedSitesInTheActiveTab() {
        #expect(
            WebNotificationPermissionPolicy.requestOutcome(
                stored: .ask, isPrivate: false, isActiveTab: true, isSystemDenied: false
            ) == .prompt
        )
        #expect(
            WebNotificationPermissionPolicy.requestOutcome(
                stored: .ask, isPrivate: false, isActiveTab: false, isSystemDenied: false
            ) == .resolve(.default)
        )
        #expect(
            WebNotificationPermissionPolicy.requestOutcome(
                stored: .ask, isPrivate: false, isActiveTab: true, isSystemDenied: true
            ) == .resolve(.denied)
        )
        #expect(
            WebNotificationPermissionPolicy.requestOutcome(
                stored: .allow, isPrivate: false, isActiveTab: true, isSystemDenied: false
            ) == .resolve(.granted)
        )
        #expect(
            WebNotificationPermissionPolicy.requestOutcome(
                stored: .deny, isPrivate: false, isActiveTab: true, isSystemDenied: false
            ) == .resolve(.denied)
        )
    }

    @Test func onlyAllowedSitesCanShow() {
        #expect(WebNotificationPermissionPolicy.canShow(stored: .allow, isPrivate: false))
        #expect(!WebNotificationPermissionPolicy.canShow(stored: .ask, isPrivate: false))
        #expect(!WebNotificationPermissionPolicy.canShow(stored: .deny, isPrivate: false))
    }
}

@MainActor
struct SitePermissionStateTests {
    @Test func decodesLegacyBoolValues() throws {
        let decoder = JSONDecoder()
        #expect(try decoder.decode([SitePermissionState].self, from: Data("[true, false]".utf8)) == [.allow, .ask])
        #expect(
            try decoder.decode([SitePermissionState].self, from: Data(#"["allow", "deny", "ask"]"#.utf8))
                == [.allow, .deny, .ask]
        )
    }

    @Test func storesNotificationChoicesWithoutTouchingOtherPermissions() {
        let store = SettingsStore.shared
        let host = "ora-tests-\(UUID().uuidString).example"
        defer { store.removeSitePermission(host: host) }

        #expect(store.notificationPermission(for: host) == .ask)

        store.upsertSitePermission(SitePermissionSettings(
            host: host,
            camera: true,
            microphone: false,
            location: false,
            notifications: .ask
        ))
        store.setNotificationPermission(.allow, for: host)
        #expect(store.notificationPermission(for: host) == .allow)
        #expect(store.sitePermissions[host]?.camera == true)

        store.setNotificationPermission(.deny, for: host)
        #expect(store.notificationPermission(for: host) == .deny)
    }
}
