import CoreGraphics
@testable import Ora
import Testing

struct ZoomLevelsTests {
    @Test func zoomInMovesToTheNextStep() {
        #expect(ZoomLevels.next(after: 1.0) == 1.1)
        #expect(ZoomLevels.next(after: 1.25) == 1.5)
    }

    @Test func zoomOutMovesToThePreviousStep() {
        #expect(ZoomLevels.previous(before: 1.0) == 0.9)
        #expect(ZoomLevels.previous(before: 0.67) == 0.5)
    }

    @Test func zoomStopsAtTheLimits() {
        #expect(ZoomLevels.next(after: 3.0) == 3.0)
        #expect(ZoomLevels.previous(before: 0.5) == 0.5)
    }

    @Test func aZoomBetweenStepsMovesToTheNearestStepInThatDirection() {
        #expect(ZoomLevels.next(after: 1.17) == 1.25)
        #expect(ZoomLevels.previous(before: 1.17) == 1.1)
    }

    @Test func percentIsRounded() {
        #expect(ZoomLevels.percent(0.67) == 67)
        #expect(ZoomLevels.percent(1.25) == 125)
    }

    @Test func actualSizeIgnoresFloatingPointNoise() {
        #expect(ZoomLevels.isActualSize(1.0000001))
        #expect(!ZoomLevels.isActualSize(1.1))
    }
}
