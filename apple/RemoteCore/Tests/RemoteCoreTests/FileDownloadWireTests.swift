import Foundation
import Testing

@testable import RemoteCore

@Suite struct FileDownloadWireTests {
    private let id = UUID()

    @Test func aRangeAnsweredByAnOlderMacHasNoChecksum() throws {
        let current = try JSONEncoder().encode(TerminalEvent.fileRange(sessionID: id, path: "/a", offset: 0, totalBytes: 1, data: Data([1]), md5: "abc"))
        var object = try #require(JSONSerialization.jsonObject(with: current) as? [String: Any])
        var body = try #require(object["fileRange"] as? [String: Any])
        body.removeValue(forKey: "md5")
        object["fileRange"] = body
        let old = try JSONSerialization.data(withJSONObject: object)
        let decoded = try JSONDecoder().decode(TerminalEvent.self, from: old)
        #expect(decoded == .fileRange(sessionID: id, path: "/a", offset: 0, totalBytes: 1, data: Data([1]), md5: nil))
    }
}
