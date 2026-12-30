import Foundation

/// The folder the Files browser was last in, kept per Mac so a reconnect lands there instead of at the home folder.
public struct FolderMemory {
    private let defaults: UserDefaults
    private let key: String

    public init(defaults: UserDefaults = .standard, key: String = "Peering.lastFilesFolders") {
        self.defaults = defaults
        self.key = key
    }

    public func folder(forHostID hostID: String) -> String? {
        stored[hostID]
    }

    public func remember(_ path: String, forHostID hostID: String) {
        guard path.hasPrefix("/"), stored[hostID] != path else { return }
        var all = stored
        all[hostID] = path
        defaults.set(all, forKey: key)
    }

    public func forget(forHostID hostID: String) {
        var all = stored
        guard all.removeValue(forKey: hostID) != nil else { return }
        defaults.set(all, forKey: key)
    }

    private var stored: [String: String] {
        defaults.dictionary(forKey: key) as? [String: String] ?? [:]
    }
}
