import Foundation
import RemoteCore

/// Which app's text focus the phone may follow: the one whose picture it is looking at.
public enum ViewedProcess {
    /// The process that owns what `source` shows, or `nil` when the picture is not one app's (a display, a mosaic, or nothing) and focus anywhere on it may be followed.
    public static func owning(_ source: CaptureSource?, ownerOfWindow: (UInt32) -> Int32?) -> Int32? {
        switch source {
        case .application(let pid): return pid
        case .window(let id): return ownerOfWindow(id)
        case .display, .mosaic, nil: return nil
        }
    }

    /// A focus in another app is not where the phone is looking: following it moved the picture to a caret it cannot show, and opened the keyboard for typing that goes elsewhere.
    public static func admits(focusedProcess: Int32, viewed: Int32?) -> Bool {
        viewed.map { $0 == focusedProcess } ?? true
    }
}
