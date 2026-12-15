enum DevicePreset: String, CaseIterable, Identifiable {
    case iPhoneSE
    case iPhone
    case iPhoneProMax
    case iPadMini
    case iPad
    case iPadPro13
    case responsive

    static let iPhoneUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 "
        + "(KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1"
    static let iPadUserAgent = "Mozilla/5.0 (iPad; CPU OS 17_5 like Mac OS X) AppleWebKit/605.1.15 "
        + "(KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1"
    static let defaultResponsiveSize = DeviceSize(width: 800, height: 600)

    var id: String {
        rawValue
    }

    // Returns the name shown in the device picker.
    var title: String {
        switch self {
        case .iPhoneSE: "iPhone SE"
        case .iPhone: "iPhone"
        case .iPhoneProMax: "iPhone Pro Max"
        case .iPadMini: "iPad mini"
        case .iPad: "iPad"
        case .iPadPro13: "iPad Pro 13\""
        case .responsive: "Responsive"
        }
    }

    // Returns a short machine name, such as iphone-pro-max.
    var toolName: String {
        switch self {
        case .iPhoneSE: "iphone-se"
        case .iPhone: "iphone"
        case .iPhoneProMax: "iphone-pro-max"
        case .iPadMini: "ipad-mini"
        case .iPad: "ipad"
        case .iPadPro13: "ipad-pro-13"
        case .responsive: "responsive"
        }
    }

    // Returns the portrait viewport in CSS px.
    var portraitSize: DeviceSize {
        switch self {
        case .iPhoneSE: DeviceSize(width: 375, height: 667)
        case .iPhone: DeviceSize(width: 390, height: 844)
        case .iPhoneProMax: DeviceSize(width: 440, height: 956)
        case .iPadMini: DeviceSize(width: 744, height: 1133)
        case .iPad: DeviceSize(width: 820, height: 1180)
        case .iPadPro13: DeviceSize(width: 1032, height: 1376)
        case .responsive: Self.defaultResponsiveSize
        }
    }

    // Returns the user agent the device sends, or nil to keep the desktop one.
    var userAgent: String? {
        switch self {
        case .iPhoneSE, .iPhone, .iPhoneProMax: Self.iPhoneUserAgent
        case .iPadMini, .iPad, .iPadPro13: Self.iPadUserAgent
        case .responsive: nil
        }
    }

    // Tells whether the width and height can be edited.
    var hasCustomSize: Bool {
        self == .responsive
    }
}
