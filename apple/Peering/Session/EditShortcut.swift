import RemoteCore
import SwiftUI

/// The editing keys offered as buttons, defined once for every bar that offers them.
enum EditShortcut: CaseIterable {
    case copy, paste, cut, undo

    var title: String {
        switch self {
        case .copy: String(localized: "Copy")
        case .paste: String(localized: "Paste")
        case .cut: String(localized: "Cut")
        case .undo: String(localized: "Undo")
        }
    }

    var symbol: String {
        switch self {
        case .copy: "doc.on.doc"
        case .paste: "doc.on.clipboard"
        case .cut: "scissors"
        case .undo: "arrow.uturn.backward"
        }
    }

    var letter: String {
        switch self {
        case .copy: "C"
        case .paste: "V"
        case .cut: "X"
        case .undo: "Z"
        }
    }

    var keyCode: UInt16 {
        switch self {
        case .copy: MacKeyCode.c
        case .paste: MacKeyCode.v
        case .cut: MacKeyCode.x
        case .undo: MacKeyCode.z
        }
    }
}
