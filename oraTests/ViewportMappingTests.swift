import CoreGraphics
@testable import Ora
import Testing

struct ViewportMappingTests {
    @Test func pageScaleIsThePageZoomTimesTheMagnification() {
        #expect(ViewportMapping.pageScale(pageZoom: 0.5, magnification: 1) == 0.5)
        #expect(ViewportMapping.pageScale(pageZoom: 0.5, magnification: 2) == 1)
    }

    @Test func viewPointsBecomeCSSPointsDividedByTheScale() {
        let flipped = ViewportMapping.cssPoint(CGPoint(x: 241.8, y: 523.28), scale: 0.62, boundsHeight: 523, isFlipped: true)
        #expect(abs(flipped.x - 390) < 0.0001)
        #expect(abs(flipped.y - 844) < 0.0001)
        let unflipped = ViewportMapping.cssPoint(CGPoint(x: 5, y: 350), scale: 0.5, boundsHeight: 400, isFlipped: false)
        #expect(unflipped == CGPoint(x: 10, y: 100))
        #expect(ViewportMapping.cssPoint(CGPoint(x: 1, y: 1), scale: 0, boundsHeight: 1, isFlipped: true) == .zero)
    }

    @Test func aPageAtFullScaleMapsPointsOneToOne() {
        let point = ViewportMapping.cssPoint(CGPoint(x: 30, y: 40), scale: 1, boundsHeight: 500, isFlipped: true)
        #expect(point == CGPoint(x: 30, y: 40))
        let rect = CGRect(x: 10, y: 20, width: 100, height: 30)
        #expect(ViewportMapping.viewRect(rect, scale: 1) == rect)
    }

    @Test func rectsScaleByTheZoom() {
        let rect = ViewportMapping.viewRect(CGRect(x: 20, y: 40, width: 390, height: 844), scale: 0.5)
        #expect(rect == CGRect(x: 10, y: 20, width: 195, height: 422))
    }
}
