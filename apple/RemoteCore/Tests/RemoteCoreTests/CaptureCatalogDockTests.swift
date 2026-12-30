import Foundation
import Testing

@testable import RemoteCore

@Suite struct CaptureCatalogDockTests {
    @Test func aCatalogFromAHostWithoutTheFieldDecodesWithNoDock() throws {
        let old = Data(#"{"displays":[],"applications":[],"windows":[],"installedApplications":[]}"#.utf8)
        let catalog = try JSONDecoder().decode(CaptureCatalog.self, from: old)
        #expect(catalog.dockBundleIdentifiers == nil)
    }
}
