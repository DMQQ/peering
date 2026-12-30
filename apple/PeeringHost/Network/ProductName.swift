import Darwin
import Foundation
import IOKit

enum ProductName {
    /// "MacBook Pro (14-inch, 2023)" from the device tree. An Intel Mac has none there and gives its identifier ("iMac19,1"), which on Apple silicon ("Mac14,9") would not say what the machine is.
    static let ofThisMac: String? = deviceTreeName ?? modelIdentifier

    private static var deviceTreeName: String? {
        let entry = IORegistryEntryFromPath(kIOMainPortDefault, "IODeviceTree:/product")
        guard entry != IO_OBJECT_NULL else { return nil }
        defer { IOObjectRelease(entry) }
        let value = IORegistryEntryCreateCFProperty(entry, "product-name" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
        guard let bytes = value as? Data else { return nil }
        let name = String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
        return name.isEmpty ? nil : name
    }

    private static var modelIdentifier: String? {
        var size = 0
        guard sysctlbyname("hw.model", nil, &size, nil, 0) == 0, size > 1 else { return nil }
        var bytes = [UInt8](repeating: 0, count: size)
        guard sysctlbyname("hw.model", &bytes, &size, nil, 0) == 0 else { return nil }
        return String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
    }
}
