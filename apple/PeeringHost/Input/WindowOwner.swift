import CoreGraphics
import Foundation

enum WindowOwner {
    /// The process that owns a window, or `nil` once the window is gone.
    static func processID(ofWindow id: UInt32) -> Int32? {
        guard let info = CGWindowListCopyWindowInfo([.optionIncludingWindow], CGWindowID(id)) as? [[String: Any]],
              let owner = info.first?[kCGWindowOwnerPID as String] as? Int32
        else { return nil }
        return owner
    }
}
