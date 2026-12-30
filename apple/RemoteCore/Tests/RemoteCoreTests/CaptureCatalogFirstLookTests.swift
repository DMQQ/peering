import CoreGraphics
import Testing
@testable import RemoteCore

@Suite("Catalogue first look")
struct CaptureCatalogFirstLookTests {
    @Test("leaves out only the installed apps, whose icons are most of the bytes")
    func dropsInstalledOnly() {
        func source(_ kind: CaptureSourceDescriptor.Kind, _ source: CaptureSource) -> CaptureSourceDescriptor {
            CaptureSourceDescriptor(kind: kind, title: "T", source: source, pixelSize: CGSize(width: 8, height: 6))
        }
        let display = source(.display, .display(1))
        let application = source(.application, .application(2))
        let window = source(.window, .window(3))
        let spaces = SpaceInfo(displays: [SpaceDisplay(displayID: 1, count: 2, current: 1)])
        let full = CaptureCatalog(
            displays: [display], applications: [application], windows: [window],
            installedApplications: [InstalledApplicationDescriptor(bundleIdentifier: "a", title: "A", iconPNGData: nil)],
            spaceInfo: spaces,
            dockBundleIdentifiers: ["a"],
            runningBundleIdentifiers: ["b"]
        )
        let first = full.withoutInstalledApplications
        #expect(first.installedApplications.isEmpty)
        #expect(first.displays == [display])
        #expect(first.applications == [application])
        #expect(first.windows == [window])
        #expect(first.spaceInfo == spaces)
        #expect(first.dockBundleIdentifiers == ["a"])
        #expect(first.runningBundleIdentifiers == ["b"])
    }
}
