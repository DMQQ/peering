import Testing
@testable import RemoteCore

@Suite("Catalogue first look")
struct CaptureCatalogFirstLookTests {
    @Test("leaves out only the installed apps, whose icons are most of the bytes")
    func dropsInstalledOnly() {
        let full = CaptureCatalog(
            installedApplications: [InstalledApplicationDescriptor(bundleIdentifier: "a", title: "A", iconPNGData: nil)],
            dockBundleIdentifiers: ["a"],
            runningBundleIdentifiers: ["b"]
        )
        let first = full.withoutInstalledApplications
        #expect(first.installedApplications.isEmpty)
        #expect(first.dockBundleIdentifiers == ["a"])
        #expect(first.runningBundleIdentifiers == ["b"])
        #expect(first != full)
    }
}
