import Testing
@testable import PeeringKit

struct FileKindTests {
    @Test func aFolderIsAFolderWhateverItsName() {
        #expect(FileKind.of(name: "photos.png", isDirectory: true) == .folder)
    }

    @Test func theExtensionDecidesRegardlessOfCase() {
        #expect(FileKind.of(name: "Shot.PNG", isDirectory: false) == .image)
        #expect(FileKind.of(name: "main.swift", isDirectory: false) == .code)
        #expect(FileKind.of(name: "backup.tar.gz", isDirectory: false) == .archive)
    }

    @Test func anExecutableWithoutAKnownExtensionIsAProgram() {
        #expect(FileKind.of(name: "build", isDirectory: false, isExecutable: true) == .executable)
        #expect(FileKind.of(name: "build", isDirectory: false) == .other)
    }

    @Test func aKnownExtensionOutranksTheExecutableBit() {
        #expect(FileKind.of(name: "run.sh", isDirectory: false, isExecutable: true) == .code)
    }
}
