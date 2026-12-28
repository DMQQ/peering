import Foundation

/// The preferences file behind `UserDefaults.standard`, read directly, because `UserDefaults` answers `nil` both for a key never set and for a file it could not open.
enum DeviceIDFile {
    static func read(key: String, at url: URL) -> DeviceIDRead {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return .absent
        } catch {
            return .unreadable
        }
        // Bytes that are not a property list hold no ID for any build to find, so they count as absent.
        let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        return (plist?[key] as? String).map(DeviceIDRead.value) ?? .absent
    }

    /// The path is where the system keeps the app's own domain. It is not documented, so a wrong guess must read as `absent`, which is how this behaved before the file was consulted.
    static func readStandard(key: String) -> DeviceIDRead {
        #if os(iOS)
        guard let bundleID = Bundle.main.bundleIdentifier,
              let library = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first
        else { return .absent }
        return read(key: key, at: library.appendingPathComponent("Preferences/\(bundleID).plist"))
        #else
        // A Mac's host starts inside a login session, where its preferences are readable, and the system writes the file late: the file would know less than the defaults do.
        return .absent
        #endif
    }
}
