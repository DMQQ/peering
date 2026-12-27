import Testing
@testable import PeeringKit

struct DiagnosticCallerTests {
    @Test("the file that asked is named without its module or extension, and the function without its argument list")
    func aCallerIsNamedByFileAndFunction() {
        #expect(DiagnosticCaller.name(fileID: "Peering/SourcesPanel+Tiles.swift", function: "choose(_:)") == "SourcesPanel+Tiles choose")
        #expect(DiagnosticCaller.name(fileID: "Peering/MacSession+HostEvents.swift", function: "apply(catalog:)") == "MacSession+HostEvents apply")
    }

    @Test func aCallFromAViewsBodyIsStillNamedByItsFile() {
        #expect(DiagnosticCaller.name(fileID: "Peering/SessionSurface+Picture.swift", function: "body") == "SessionSurface+Picture body")
    }

    @Test func aFileWithNoFolderOrExtensionIsLeftAsItIs() {
        #expect(DiagnosticCaller.name(fileID: "Probe", function: "run()") == "Probe run")
    }
}
