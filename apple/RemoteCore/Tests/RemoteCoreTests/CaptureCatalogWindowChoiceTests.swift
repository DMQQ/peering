import Testing

@testable import RemoteCore

@Suite struct CaptureCatalogWindowChoiceTests {
    private func window(_ id: UInt32, of bundle: String) -> CaptureSourceDescriptor {
        CaptureSourceDescriptor(kind: .window, title: "Window \(id)", bundleIdentifier: bundle, source: .window(id), pixelSize: .zero)
    }

    @Test func anAppWithTwoWindowsHasAChoiceOfItsOwnOnly() {
        let catalog = CaptureCatalog(windows: [window(1, of: "a"), window(2, of: "b"), window(3, of: "a")])
        #expect(catalog.windows(ofApplication: "a").map(\.source) == [.window(1), .window(3)])
        #expect(catalog.offersWindowChoice(application: "a"))
    }

    @Test func oneWindowOrNoneIsNoChoice() {
        let catalog = CaptureCatalog(windows: [window(1, of: "a"), window(2, of: "b")])
        #expect(!catalog.offersWindowChoice(application: "a"))
        #expect(!catalog.offersWindowChoice(application: "absent"))
    }
}
