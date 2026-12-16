import CoreGraphics

enum ViewportMapping {
    // Returns how many view points one CSS pixel takes for a page zoom and a magnification.
    static func pageScale(pageZoom: CGFloat, magnification: CGFloat) -> CGFloat {
        pageZoom * magnification
    }

    // Converts a point in the web view to a CSS point of the viewport.
    static func cssPoint(_ point: CGPoint, scale: CGFloat, boundsHeight: CGFloat, isFlipped: Bool) -> CGPoint {
        guard scale > 0 else { return .zero }
        let y = isFlipped ? point.y : boundsHeight - point.y
        return CGPoint(x: point.x / scale, y: y / scale)
    }

    // Converts a CSS rectangle of the viewport to a rectangle in a flipped web view.
    static func viewRect(_ rect: CGRect, scale: CGFloat) -> CGRect {
        CGRect(x: rect.minX * scale, y: rect.minY * scale, width: rect.width * scale, height: rect.height * scale)
    }
}
