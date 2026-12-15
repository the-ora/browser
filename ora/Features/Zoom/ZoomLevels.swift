import CoreGraphics

/// The page zoom steps that Zoom In and Zoom Out move through.
enum ZoomLevels {
    static let steps: [CGFloat] = [0.5, 0.67, 0.75, 0.8, 0.9, 1.0, 1.1, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0]
    static let actualSize: CGFloat = 1.0
    private static let tolerance: CGFloat = 0.001

    /// Returns the first step above the zoom, or the largest step.
    static func next(after zoom: CGFloat) -> CGFloat {
        steps.first { $0 > zoom + tolerance } ?? steps[steps.count - 1]
    }

    /// Returns the last step below the zoom, or the smallest step.
    static func previous(before zoom: CGFloat) -> CGFloat {
        steps.last { $0 < zoom - tolerance } ?? steps[0]
    }

    /// Returns true when the zoom is 100%.
    static func isActualSize(_ zoom: CGFloat) -> Bool {
        abs(zoom - actualSize) < tolerance
    }

    /// Returns the zoom as a whole percent, such as 125.
    static func percent(_ zoom: CGFloat) -> Int {
        Int((zoom * 100).rounded())
    }
}
