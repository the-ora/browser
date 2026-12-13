struct ResponsiveMode: Equatable, Hashable {
    var preset: DevicePreset
    var customSize: DeviceSize?
    var orientation: DeviceOrientation = .portrait

    // Returns the mode of a preset in portrait.
    static func preset(_ preset: DevicePreset) -> ResponsiveMode {
        ResponsiveMode(preset: preset)
    }

    // Returns the portrait size: the custom size when one is set, else the preset's.
    var portraitSize: DeviceSize {
        customSize ?? preset.portraitSize
    }

    // Returns the CSS viewport of the page, after the orientation.
    var viewportSize: DeviceSize {
        orientation == .landscape ? portraitSize.swapped : portraitSize
    }

    // Returns the user agent the page gets, or nil to keep the desktop one.
    var userAgent: String? {
        preset.userAgent
    }

    // Returns the device and viewport as "iphone 390x844".
    var label: String {
        "\(preset.toolName) \(viewportSize.text)"
    }

    // Returns the mode turned to the other orientation.
    func rotated() -> ResponsiveMode {
        var mode = self
        mode.orientation = orientation.toggled
        return mode
    }

    // Returns the mode with a new viewport size, kept in the allowed range and stored as a portrait size.
    func withViewportSize(_ size: DeviceSize) -> ResponsiveMode {
        var mode = self
        let clamped = size.clamped
        mode.customSize = orientation == .landscape ? clamped.swapped : clamped
        return mode
    }

    // Returns the mode switched to another preset, keeping the orientation.
    func switched(to newPreset: DevicePreset) -> ResponsiveMode {
        var mode = self
        mode.preset = newPreset
        mode.customSize = newPreset.hasCustomSize && preset.hasCustomSize ? customSize : nil
        return mode
    }
}
