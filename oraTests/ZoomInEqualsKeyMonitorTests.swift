import AppKit
@testable import Ora
import Testing

struct ZoomInEqualsKeyMonitorTests {
    @Test func commandEqualsZoomsIn() {
        #expect(ZoomInEqualsKeyMonitor.isZoomInKey(characters: "=", modifiers: [.command]))
    }

    @Test func otherEqualsChordsDoNotZoomIn() {
        #expect(!ZoomInEqualsKeyMonitor.isZoomInKey(characters: "=", modifiers: []))
        #expect(!ZoomInEqualsKeyMonitor.isZoomInKey(characters: "=", modifiers: [.command, .option]))
        #expect(!ZoomInEqualsKeyMonitor.isZoomInKey(characters: "-", modifiers: [.command]))
    }
}
