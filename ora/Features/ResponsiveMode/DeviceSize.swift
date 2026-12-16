import CoreGraphics

struct DeviceSize: Equatable, Hashable {
    static let allowedSides = 200 ... 4000

    var width: Int
    var height: Int

    // Returns the size with width and height swapped.
    var swapped: DeviceSize {
        DeviceSize(width: height, height: width)
    }

    // Returns the size as a CGSize in CSS px.
    var cgSize: CGSize {
        CGSize(width: width, height: height)
    }

    // Returns the size as "WxH".
    var text: String {
        "\(width)x\(height)"
    }

    // Returns the size with each side limited to the allowed range.
    var clamped: DeviceSize {
        DeviceSize(width: Self.clampedSide(width), height: Self.clampedSide(height))
    }

    // Limits one side to the allowed range.
    static func clampedSide(_ side: Int) -> Int {
        min(max(side, allowedSides.lowerBound), allowedSides.upperBound)
    }
}
