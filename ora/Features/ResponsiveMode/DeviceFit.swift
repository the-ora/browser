import CoreGraphics

struct DeviceFit: Equatable {
    let frameSize: CGSize
    let zoom: CGFloat

    // Returns the zoom as a whole percentage.
    var percent: Int {
        Int((zoom * 100).rounded())
    }

    // Returns the CSS viewport WebKit gives a web view of this frame and zoom (whole view points, floored).
    var cssViewport: DeviceSize {
        let zoom = Float(zoom)
        return DeviceSize(
            width: Int((Float(frameSize.width.rounded(.down)) / zoom).rounded(.down)),
            height: Int((Float(frameSize.height.rounded(.down)) / zoom).rounded(.down))
        )
    }
}
