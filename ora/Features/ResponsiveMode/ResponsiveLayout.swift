import CoreGraphics

enum ResponsiveLayout {
    static let inset: CGFloat = 24
    static let minimumZoom: CGFloat = 0.1

    // Returns the largest scale, at most 1, at which a viewport fits in a content area with an inset.
    static func fitScale(viewport: DeviceSize, content: CGSize, inset: CGFloat = inset) -> CGFloat {
        guard viewport.width > 0, viewport.height > 0 else { return 1 }
        let width = (content.width - 2 * inset) / CGFloat(viewport.width)
        let height = (content.height - 2 * inset) / CGFloat(viewport.height)
        return max(min(width, height, 1), minimumZoom)
    }

    // Returns a whole-point frame and a zoom, near the fit scale, that give exactly the viewport in CSS px.
    static func fit(viewport: DeviceSize, content: CGSize, inset: CGFloat = inset) -> DeviceFit {
        let scale = fitScale(viewport: viewport, content: content, inset: inset)
        if scale >= 1 {
            return DeviceFit(frameSize: viewport.cgSize, zoom: 1)
        }
        let width = Double(viewport.width)
        let height = Double(viewport.height)
        var frameWidth = (width * Double(scale)).rounded(.down)
        for _ in 0 ..< 64 where frameWidth >= 1 {
            if let fit = exactFit(frameWidth: frameWidth, width: width, height: height) { return fit }
            frameWidth -= 1
        }
        let fallback = CGSize(width: (width * Double(scale)).rounded(), height: (height * Double(scale)).rounded())
        return DeviceFit(frameSize: fallback, zoom: scale)
    }

    // Returns the frame centred in a content area.
    static func centredFrame(_ size: CGSize, in content: CGSize) -> CGRect {
        CGRect(
            x: ((content.width - size.width) / 2).rounded(.down),
            y: ((content.height - size.height) / 2).rounded(.down),
            width: size.width,
            height: size.height
        )
    }

    // Finds a whole frame height and a zoom for which both sides floor to the viewport.
    private static func exactFit(frameWidth: Double, width: Double, height: Double) -> DeviceFit? {
        let low = frameWidth / (width + 1)
        let high = frameWidth / width
        var frameHeight = (low * height).rounded(.down) + 1
        while frameHeight < high * (height + 1) {
            let zoomLow = max(low, frameHeight / (height + 1))
            let zoomHigh = min(high, frameHeight / height)
            if zoomLow < zoomHigh {
                let zoom = (zoomLow + zoomHigh) / 2
                return DeviceFit(frameSize: CGSize(width: frameWidth, height: frameHeight), zoom: CGFloat(zoom))
            }
            frameHeight += 1
        }
        return nil
    }
}
