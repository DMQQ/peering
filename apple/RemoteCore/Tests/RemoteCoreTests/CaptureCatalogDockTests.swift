import Foundation
import Testing

@testable import RemoteCore

@Suite struct CaptureCatalogDockTests {
    @Test func aCatalogFromAHostWithoutTheFieldDecodesWithNoDock() throws {
        let old = Data(#"{"displays":[],"applications":[],"windows":[],"installedApplications":[]}"#.utf8)
        let catalog = try JSONDecoder().decode(CaptureCatalog.self, from: old)
        #expect(catalog.dockBundleIdentifiers == nil)
    }

    @Test func theDockSurvivesARoundTrip() throws {
        let catalog = CaptureCatalog(dockBundleIdentifiers: ["com.apple.Safari", "com.apple.Notes"])
        let decoded = try JSONDecoder().decode(CaptureCatalog.self, from: JSONEncoder().encode(catalog))
        #expect(decoded.dockBundleIdentifiers == ["com.apple.Safari", "com.apple.Notes"])
    }
}
