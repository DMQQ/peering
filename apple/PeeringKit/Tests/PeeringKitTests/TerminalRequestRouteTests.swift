import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

@Suite("Each terminal request has one owner, and a file request is checked against the id it came with")
struct TerminalRequestRouteTests {
    private let shell = UUID()

    private var shellRequests: [TerminalRequest] {
        [
            .list, .create,
            .input(sessionID: shell, data: Data("ls\n".utf8)),
            .resize(sessionID: shell, columns: 80, rows: 24),
            .rename(sessionID: shell, name: "Build"),
            .retitle(sessionID: shell, command: "make"),
            .close(sessionID: shell),
        ]
    }

    private var fileRequests: [TerminalRequest] {
        [
            .searchFiles(sessionID: shell, query: "notes"),
            .listDirectory(sessionID: shell, path: nil),
            .readFile(sessionID: shell, path: "/a"),
            .readRange(sessionID: shell, path: "/a", offset: 64),
            .archiveFolder(sessionID: shell, path: "/folder"),
            .beginWrite(sessionID: shell, path: "/a", totalBytes: 3, md5: "abc"),
            .writeChunk(sessionID: shell, path: "/a", data: Data([1, 2, 3]), isLast: true),
            .changeFile(sessionID: shell, operation: .delete(path: "/a")),
        ]
    }

    private var deviceRequests: [TerminalRequest] {
        [.agents, .startBrowser(id: shell), .registerPushToken(Data([0xAB]))]
    }

    @Test func theShellsAnswerWhatIsAskedOfAShell() {
        let routed = shellRequests.map(TerminalRequestRoute.init)

        #expect(routed == [
            .shells(.list), .shells(.create),
            .shells(.input(sessionID: shell, data: Data("ls\n".utf8))),
            .shells(.resize(sessionID: shell, columns: 80, rows: 24)),
            .shells(.rename(sessionID: shell, name: "Build")),
            .shells(.retitle(sessionID: shell, command: "make")),
            .shells(.close(sessionID: shell)),
        ])
    }

    /// The id is what the one permission check is made against, so a file request that lost it would be answered for anybody.
    @Test func aFileRequestKeepsTheIdItCameWithAndEverythingItSaid() {
        let routed = fileRequests.map(TerminalRequestRoute.init)

        #expect(routed == [
            .files(scope: shell, .search(query: "notes")),
            .files(scope: shell, .list(path: nil)),
            .files(scope: shell, .read(path: "/a")),
            .files(scope: shell, .readRange(path: "/a", offset: 64)),
            .files(scope: shell, .archive(path: "/folder")),
            .files(scope: shell, .beginWrite(path: "/a", totalBytes: 3, md5: "abc")),
            .files(scope: shell, .writeChunk(path: "/a", data: Data([1, 2, 3]), isLast: true)),
            .files(scope: shell, .change(.delete(path: "/a"))),
        ])
    }

    /// Opening a browsing scope is how a phone with no shell gets an id to browse with, so it cannot itself need one.
    @Test func whatNeedsNoShellIsNotCheckedAgainstOne() {
        let routed = deviceRequests.map(TerminalRequestRoute.init)

        #expect(routed == [
            .device(.agents),
            .device(.startBrowser(id: shell)),
            .device(.registerPushToken(Data([0xAB]))),
        ])
    }
}
