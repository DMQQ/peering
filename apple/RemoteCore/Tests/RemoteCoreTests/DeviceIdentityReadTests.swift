import Foundation
import Testing

@testable import RemoteCore

@Suite("A device ID is minted only when it is known to be absent")
struct DeviceIDDecisionTests {
    @Test func theStoredIDIsUsedWithoutLookingAtTheFile() {
        var looked = false
        let decision = DeviceIDDecision.decide(stored: "phone-1") {
            looked = true
            return .unreadable
        }
        #expect(decision == .use("phone-1"))
        #expect(looked == false)
    }

    @Test func noStoredIDAndNoneOnDiskMintsOne() {
        #expect(DeviceIDDecision.decide(stored: nil) { .absent } == .mint)
        #expect(DeviceIDDecision.decide(stored: "") { .absent } == .mint)
        #expect(DeviceIDDecision.decide(stored: nil) { .value("") } == .mint)
    }

    @Test func noStoredIDWhileTheFileCannotBeReadMintsNothing() {
        #expect(DeviceIDDecision.decide(stored: nil) { .unreadable } == .withhold)
        #expect(DeviceIDDecision.decide(stored: "") { .unreadable } == .withhold)
    }

    @Test func anIDTheDefaultsMissedIsTakenFromTheFile() {
        #expect(DeviceIDDecision.decide(stored: nil) { .value("phone-1") } == .use("phone-1"))
    }
}

@Suite("Loading the device identity while its ID cannot be read")
struct DeviceIdentityUnreadTests {
    private static let idKey = "Peering.deviceID"
    private let temporary = TemporaryDefaults()

    @Test func anUnreadableIDLeavesTheIdentityWithoutOneAndWritesNothing() {
        let defaults = temporary.make()
        let identity = DeviceIdentity.loadOrCreate(defaultName: "iPhone", from: defaults) { .unreadable }

        #expect(identity.id.isEmpty)
        #expect(identity.name == "iPhone")
        #expect(defaults.object(forKey: Self.idKey) == nil)
    }

    @Test func theRealIDIsLoadedOnceTheFileCanBeReadAndIsNeverReplaced() {
        let defaults = temporary.make()
        _ = DeviceIdentity.loadOrCreate(defaultName: "iPhone", from: defaults) { .unreadable }
        let later = DeviceIdentity.loadOrCreate(defaultName: "iPhone", from: defaults) { .value("phone-1") }

        #expect(later.id == "phone-1")
        #expect(defaults.object(forKey: Self.idKey) == nil)
    }

    @Test func theIDAShippedBuildStoredIsTheOneLoaded() {
        let defaults = temporary.make()
        defaults.set("8E1F2C4A-5B6D-4E7F-8091-A2B3C4D5E6F7", forKey: "Peering.deviceID")
        defaults.set("Kitchen iPad", forKey: "Peering.deviceName")

        let identity = DeviceIdentity.loadOrCreate(defaultName: "iPhone", from: defaults) { .unreadable }
        #expect(identity == DeviceIdentity(id: "8E1F2C4A-5B6D-4E7F-8091-A2B3C4D5E6F7", name: "Kitchen iPad"))
    }

    @Test func aFirstRunStoresTheIDItMintsUnderTheShippedKey() {
        let defaults = temporary.make()
        let identity = DeviceIdentity.loadOrCreate(defaultName: "iPhone", from: defaults) { .absent }

        #expect(UUID(uuidString: identity.id) != nil)
        #expect(defaults.string(forKey: Self.idKey) == identity.id)
    }
}

@Suite("Reading the device ID from a preferences file")
struct DeviceIDFileTests {
    private static let key = "Peering.deviceID"

    /// A file of its own in a folder of its own, removed when `body` returns.
    private func withFile(_ contents: Data?, _ body: (URL) throws -> Void) throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("DeviceIDFile-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("app.plist")
        try contents?.write(to: url)
        try body(url)
    }

    private func plist(_ values: [String: Any], format: PropertyListSerialization.PropertyListFormat) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: values, format: format, options: 0)
    }

    @Test func aFileThatDoesNotExistHoldsNoID() throws {
        try withFile(nil) { url in
            #expect(DeviceIDFile.read(key: Self.key, at: url) == .absent)
        }
    }

    @Test func theIDIsReadFromTheBinaryFormTheSystemWritesAndFromXML() throws {
        let values: [String: Any] = [Self.key: "phone-1", "Peering.deviceName": "iPhone"]
        try withFile(try plist(values, format: .binary)) { url in
            #expect(DeviceIDFile.read(key: Self.key, at: url) == .value("phone-1"))
        }
        try withFile(try plist(values, format: .xml)) { url in
            #expect(DeviceIDFile.read(key: Self.key, at: url) == .value("phone-1"))
        }
    }

    @Test func aReadableFileWithoutTheKeyHoldsNoID() throws {
        try withFile(try plist(["Peering.deviceName": "iPhone"], format: .binary)) { url in
            #expect(DeviceIDFile.read(key: Self.key, at: url) == .absent)
        }
    }

    @Test func aFileThatExistsAndCannotBeOpenedIsUnreadableNotAbsent() throws {
        try withFile(try plist([Self.key: "phone-1"], format: .binary)) { url in
            try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: url.path)
            #expect(DeviceIDFile.read(key: Self.key, at: url) == .unreadable)
        }
    }

    @Test func bytesThatAreNotAPropertyListHoldNoID() throws {
        try withFile(Data("not a property list".utf8)) { url in
            #expect(DeviceIDFile.read(key: Self.key, at: url) == .absent)
        }
    }
}
