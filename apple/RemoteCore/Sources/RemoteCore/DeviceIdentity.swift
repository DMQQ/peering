import Foundation
import os

private let identityLog = Logger(subsystem: "pl.dmq.peering", category: "identity")

/// Not a secret and not derived from hardware: it is a name, and the pin is what authenticates.
public struct DeviceIdentity: Sendable, Equatable {
    public let id: String
    public let name: String

    private static let idKey = "Peering.deviceID"
    private static let nameKey = "Peering.deviceName"

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }

    /// `defaultName` is supplied by the caller because the fallback differs by platform.
    ///
    /// The ID comes back empty when it could not be read (``DeviceIDDecision/withhold``): there is no ID to dial with yet, nothing was written, and the caller asks again later.
    /// `onDisk` reads the file behind `defaults`. Left out, it is the app's own preferences file for `.standard` and nothing for a suite, which is taken at its word.
    public static func loadOrCreate(
        defaultName: String,
        from defaults: UserDefaults = .standard,
        onDisk: (() -> DeviceIDRead)? = nil
    ) -> DeviceIdentity {
        let fileRead = onDisk ?? (defaults === UserDefaults.standard ? { DeviceIDFile.readStandard(key: idKey) } : { .absent })
        let id: String
        switch DeviceIDDecision.decide(stored: defaults.string(forKey: idKey), onDisk: fileRead) {
        case .use(let stored):
            id = stored
        case .mint:
            id = UUID().uuidString
            defaults.set(id, forKey: idKey)
        case .withhold:
            identityLog.error("the device ID cannot be read yet; not minting one over it")
            id = ""
        }

        let storedName = defaults.string(forKey: nameKey)
        let name = (storedName?.isEmpty == false ? storedName : nil) ?? defaultName
        return DeviceIdentity(id: id, name: name)
    }

    public func saveName(_ newName: String, to defaults: UserDefaults = .standard) {
        defaults.set(newName, forKey: Self.nameKey)
    }
}
