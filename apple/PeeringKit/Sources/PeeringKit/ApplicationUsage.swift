import Foundation

/// How often each of one Mac's apps was opened from this phone, so the dock can fill its row with the ones reached for most.
public struct ApplicationUsage {
    private let defaults: UserDefaults
    private let key: String

    public init(hostID: String, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.key = "Peering.applicationUsage.\(hostID)"
    }

    public var counts: [String: Int] {
        defaults.dictionary(forKey: key) as? [String: Int] ?? [:]
    }

    func clear() {
        defaults.removeObject(forKey: key)
    }

    public func record(_ bundleIdentifier: String) {
        var all = counts
        all[bundleIdentifier, default: 0] += 1
        defaults.set(all, forKey: key)
    }
}
