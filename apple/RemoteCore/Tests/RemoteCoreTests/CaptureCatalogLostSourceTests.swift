import CoreGraphics
import Testing

@testable import RemoteCore

@Suite("Noticing that the window or app shown has gone from the Mac")
struct CaptureCatalogLostSourceTests {
    private func descriptor(_ source: CaptureSource, kind: CaptureSourceDescriptor.Kind) -> CaptureSourceDescriptor {
        CaptureSourceDescriptor(kind: kind, title: "", source: source, pixelSize: CGSize(width: 100, height: 100))
    }

    private var catalog: CaptureCatalog {
        CaptureCatalog(
            displays: [descriptor(.display(1), kind: .display)],
            applications: [descriptor(.application(42), kind: .application)],
            windows: [descriptor(.window(7), kind: .window)]
        )
    }

    @Test("a window or app still listed is not lost")
    func stillListed() {
        #expect(!catalog.hasLost(sourceID: CaptureSource.window(7).stableID))
        #expect(!catalog.hasLost(sourceID: CaptureSource.application(42).stableID))
    }

    @Test("a window closed or an app quit on the Mac is lost")
    func closedOrQuit() {
        #expect(catalog.hasLost(sourceID: CaptureSource.window(8).stableID))
        #expect(catalog.hasLost(sourceID: CaptureSource.application(43).stableID))
    }

    @Test("a display or an arrangement missing from the list is left to its own handling")
    func displaysAndArrangementsAreNotLost() {
        #expect(!catalog.hasLost(sourceID: CaptureSource.display(2).stableID))
        #expect(!catalog.hasLost(sourceID: "mosaic:abc"))
    }
}
