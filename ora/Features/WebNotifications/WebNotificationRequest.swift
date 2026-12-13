import Foundation

/// A message from the `window.Notification` shim injected by `OraBrowserScripts`
/// (the-ora/browser#183). The body comes from the page, so it is untrusted:
/// every field is type-checked and size-limited here before anything uses it.
enum WebNotificationRequest: Equatable {
    case permissionState
    case requestPermission
    case show(WebNotificationContent)
    case close(WebNotificationReference)

    static let messageName = "oraNotifications"

    static let maxTitleLength = 256
    static let maxBodyLength = 1024
    static let maxTagLength = 256
    static let maxIDLength = 64

    init?(body: Any?) {
        guard let fields = body as? [String: Any],
              let type = fields["type"] as? String
        else {
            return nil
        }

        switch type {
        case "permission":
            self = .permissionState
        case "requestPermission":
            self = .requestPermission
        case "show":
            guard let reference = WebNotificationReference(fields: fields),
                  let title = fields["title"] as? String
            else {
                return nil
            }
            self = .show(
                WebNotificationContent(
                    reference: reference,
                    title: String(title.prefix(Self.maxTitleLength)),
                    body: String(((fields["body"] as? String) ?? "").prefix(Self.maxBodyLength)),
                    iconURL: Self.iconURL(from: fields["icon"]),
                    isSilent: (fields["silent"] as? Bool) ?? false
                )
            )
        case "close":
            guard let reference = WebNotificationReference(fields: fields) else {
                return nil
            }
            self = .close(reference)
        default:
            return nil
        }
    }

    /// Only https icons are fetched: anything else would let a page make Ora
    /// read local files or reach plain-http hosts on its behalf.
    private static func iconURL(from value: Any?) -> URL? {
        guard let string = value as? String,
              string.count <= 2048,
              let url = URL(string: string),
              url.scheme?.lowercased() == "https",
              url.host?.isEmpty == false
        else {
            return nil
        }
        return url
    }
}

/// Identifies one notification of a page: the id the shim generated, and the
/// optional tag with which a site replaces its earlier notification.
struct WebNotificationReference: Equatable {
    let id: String
    let tag: String

    init?(id: String, tag: String) {
        guard Self.isValidID(id), tag.count <= WebNotificationRequest.maxTagLength else {
            return nil
        }
        self.id = id
        self.tag = tag
    }

    fileprivate init?(fields: [String: Any]) {
        guard let id = fields["id"] as? String else {
            return nil
        }
        self.init(id: id, tag: (fields["tag"] as? String) ?? "")
    }

    /// The id is later interpolated into JavaScript to dispatch the click event,
    /// so it is limited to characters that need no escaping.
    static func isValidID(_ id: String) -> Bool {
        guard !id.isEmpty, id.count <= WebNotificationRequest.maxIDLength else {
            return false
        }
        return id.unicodeScalars.allSatisfy { scalar in
            scalar.isASCII && (CharacterSet.alphanumerics.contains(scalar) || scalar == "-")
        }
    }

    /// Notifications with the same tag from the same site replace each other,
    /// as the Notifications API specifies; others are unique per tab.
    func systemIdentifier(host: String, tabID: UUID) -> String {
        if tag.isEmpty {
            return "web.\(tabID.uuidString).\(id)"
        }
        return "web.\(host).tag.\(tag)"
    }
}

struct WebNotificationContent: Equatable {
    let reference: WebNotificationReference
    let title: String
    let body: String
    let iconURL: URL?
    let isSilent: Bool
}

/// What a delivered notification carries so a click can find its tab again.
struct WebNotificationTarget: Equatable {
    private static let tabIDKey = "oraTabID"
    private static let notificationIDKey = "oraNotificationID"

    let tabID: UUID
    let notificationID: String

    init(tabID: UUID, notificationID: String) {
        self.tabID = tabID
        self.notificationID = notificationID
    }

    init?(userInfo: [AnyHashable: Any]) {
        guard let tabString = userInfo[Self.tabIDKey] as? String,
              let tabID = UUID(uuidString: tabString),
              let notificationID = userInfo[Self.notificationIDKey] as? String,
              WebNotificationReference.isValidID(notificationID)
        else {
            return nil
        }
        self.init(tabID: tabID, notificationID: notificationID)
    }

    var userInfo: [String: String] {
        [Self.tabIDKey: tabID.uuidString, Self.notificationIDKey: notificationID]
    }
}
