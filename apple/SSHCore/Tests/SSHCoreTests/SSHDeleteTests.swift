import Foundation
import Testing

@testable import SSHCore

@Suite("Deleting on a server")
struct SSHDeleteTests {
    /// A server's files in memory. Like the real one it lists a link's target when asked for the link as a folder, and refuses to remove a folder that is not empty.
    private actor FakeServer: SSHRemoteTree {
        enum Node { case file, folder, link(String) }
        var nodes: [String: Node]
        private(set) var removed: [String] = []

        init(_ nodes: [String: Node]) { self.nodes = nodes }

        func entries(in folder: String) throws -> [SSHRemoteEntry] {
            var folder = folder
            if case .link(let target) = nodes[folder] { folder = target }
            let dots = [SSHRemoteEntry(name: ".", isFolder: true), SSHRemoteEntry(name: "..", isFolder: true)]
            return dots + children(of: folder).sorted().map { path in
                var isFolder = false
                if case .folder = nodes[path] { isFolder = true }
                return SSHRemoteEntry(name: (path as NSString).lastPathComponent, isFolder: isFolder)
            }
        }

        func removeFile(at path: String) throws {
            if case .folder = nodes[path] { throw SSHSessionError.browse("is a folder") }
            try remove(path)
        }

        func removeEmptyFolder(at path: String) throws {
            guard case .folder = nodes[path], children(of: path).isEmpty else { throw SSHSessionError.browse("not an empty folder") }
            try remove(path)
        }

        private func remove(_ path: String) throws {
            guard nodes.removeValue(forKey: path) != nil else { throw SSHSessionError.browse("missing") }
            removed.append(path)
        }

        private func children(of folder: String) -> [String] {
            nodes.keys.filter { $0 != folder && ($0 as NSString).deletingLastPathComponent == folder }
        }
    }

    private func home(_ extra: [String: FakeServer.Node] = [:]) -> FakeServer {
        FakeServer(["/home": .folder, "/home/me": .folder, "/home/me/photos": .folder, "/home/me/photos/a.jpg": .file]
            .merging(extra) { $1 })
    }

    @Test("a link to a folder goes, and nothing in the folder does")
    func aLinkIsNotFollowed() async throws {
        let server = home(["/home/me/link": .link("/home/me/photos")])
        let note = try await SSHFileService.delete(at: "/home/me/link", start: "/home/me", in: server)
        #expect(await server.removed == ["/home/me/link"])
        #expect(note == "deleted link")
    }

    @Test("a link inside a deleted folder goes without what it points at")
    func aLinkInsideIsNotFollowed() async throws {
        let server = home(["/home/me/old": .folder, "/home/me/old/link": .link("/home/me/photos")])
        _ = try await SSHFileService.delete(at: "/home/me/old", start: "/home/me", in: server)
        #expect(await server.removed == ["/home/me/old/link", "/home/me/old"])
    }

    @Test("a folder goes with everything in it, children first, and says how many")
    func childrenGoFirst() async throws {
        let server = home(["/home/me/photos/2026": .folder, "/home/me/photos/2026/b.jpg": .file])
        let note = try await SSHFileService.delete(at: "/home/me/photos", start: "/home/me", in: server)
        #expect(await Set(server.nodes.keys) == ["/home", "/home/me"])
        #expect(note == "deleted photos and 3 more")
    }

    @Test("the root, the home folder and what holds it are refused", arguments: ["/", "/home", "/home/me"])
    func tooMuchIsRefused(path: String) async {
        let server = home()
        await #expect(throws: SSHSessionError.self) { try await SSHFileService.delete(at: path, start: "/home/me", in: server) }
        #expect(await server.removed.isEmpty)
    }

    @Test("a folder at the limit goes, and one entry more is refused before anything is removed", arguments: [(1_000, 1_001), (1_001, 0)])
    func theLimit(entries: Int, removed: Int) async {
        let files = (0..<entries).map { ("/home/me/big/\($0)", FakeServer.Node.file) }
        let server = home(Dictionary(uniqueKeysWithValues: files + [("/home/me/big", .folder)]))
        _ = try? await SSHFileService.delete(at: "/home/me/big", start: "/home/me", in: server)
        #expect(await server.removed.count == removed)
    }

    @Test("something already gone is reported and not guessed at")
    func alreadyGone() async {
        let server = home()
        await #expect(throws: SSHSessionError.self) { try await SSHFileService.delete(at: "/home/me/gone", start: "/home/me", in: server) }
        #expect(await server.removed.isEmpty)
    }
}
