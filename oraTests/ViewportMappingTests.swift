import CoreGraphics
@testable import Ora
import Testing

struct ViewportMappingTests {
    @Test func pageScaleIsThePageZoomTimesTheMagnification() {
        #expect(ViewportMapping.pageScale(pageZoom: 0.5, magnification: 1) == 0.5)
        #expect(ViewportMapping.pageScale(pageZoom: 0.5, magnification: 2) == 1)
    }

    @Test func cssPointsShrinkByTheZoomInAFlippedView() {
        let point = ViewportMapping.viewPoint(CGPoint(x: 390, y: 844), scale: 0.62, boundsHeight: 523, isFlipped: true)
        #expect(abs(point.x - 241.8) < 0.0001)
        #expect(abs(point.y - 523.28) < 0.0001)
    }

    @Test func unflippedViewsCountYFromTheBottom() {
        let point = ViewportMapping.viewPoint(CGPoint(x: 10, y: 100), scale: 0.5, boundsHeight: 400, isFlipped: false)
        #expect(point == CGPoint(x: 5, y: 350))
    }

    @Test func cssPointIsTheInverseOfViewPoint() {
        for isFlipped in [true, false] {
            let css = CGPoint(x: 123, y: 456)
            let view = ViewportMapping.viewPoint(css, scale: 0.73, boundsHeight: 616, isFlipped: isFlipped)
            let back = ViewportMapping.cssPoint(view, scale: 0.73, boundsHeight: 616, isFlipped: isFlipped)
            #expect(abs(back.x - css.x) < 0.0001)
            #expect(abs(back.y - css.y) < 0.0001)
        }
        #expect(ViewportMapping.cssPoint(CGPoint(x: 1, y: 1), scale: 0, boundsHeight: 1, isFlipped: true) == .zero)
    }

    @Test func rectsAndScrollDistancesScaleByTheZoom() {
        let rect = ViewportMapping.viewRect(CGRect(x: 0, y: 0, width: 390, height: 844), scale: 0.5)
        #expect(rect == CGRect(x: 0, y: 0, width: 195, height: 422))
        #expect(ViewportMapping.viewDelta(CGVector(dx: 0, dy: 300), scale: 0.5) == CGVector(dx: 0, dy: 150))
    }
}
