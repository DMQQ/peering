import Foundation
import Testing

@testable import PeeringKit

@Suite("Remembering the folder the Files browser was in")
struct FolderMemoryTests {
    private let temporary = TemporaryDefaults()

    private func memory() -> FolderMemory {
        FolderMemory(defaults: temporary.make())
    }

    @Test("A Mac with nothing remembered has no folder")
    func startsEmpty() {
        #expect(memory().folder(forHostID: "Studio") == nil)
    }

    @Test("The folder comes back for the Mac that was browsed")
    func remembersPerMac() {
        let memory = memory()
        memory.remember("/Users/alex/Projects", forHostID: "Studio")
        memory.remember("/Volumes/Backup", forHostID: "Laptop")
        #expect(memory.folder(forHostID: "Studio") == "/Users/alex/Projects")
        #expect(memory.folder(forHostID: "Laptop") == "/Volumes/Backup")
    }

    @Test("A later folder replaces the earlier one")
    func lastWins() {
        let memory = memory()
        memory.remember("/a", forHostID: "Studio")
        memory.remember("/a/b", forHostID: "Studio")
        #expect(memory.folder(forHostID: "Studio") == "/a/b")
    }

    @Test("Forgetting clears one Mac and leaves the others")
    func forgetsOne() {
        let memory = memory()
        memory.remember("/a", forHostID: "Studio")
        memory.remember("/b", forHostID: "Laptop")
        memory.forget(forHostID: "Studio")
        #expect(memory.folder(forHostID: "Studio") == nil)
        #expect(memory.folder(forHostID: "Laptop") == "/b")
    }

    @Test("Only absolute paths are kept")
    func ignoresRelativePaths() {
        let memory = memory()
        memory.remember("Documents", forHostID: "Studio")
        #expect(memory.folder(forHostID: "Studio") == nil)
    }
}
