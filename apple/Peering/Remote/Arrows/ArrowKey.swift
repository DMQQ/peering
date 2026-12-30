import Foundation
import RemoteCore

enum ArrowKey {
    case up, left, down, right

    var symbol: String {
        switch self {
        case .up: "arrow.up"
        case .left: "arrow.left"
        case .down: "arrow.down"
        case .right: "arrow.right"
        }
    }

    var label: String {
        switch self {
        case .up: String(localized: "Up arrow")
        case .left: String(localized: "Left arrow")
        case .down: String(localized: "Down arrow")
        case .right: String(localized: "Right arrow")
        }
    }

    var macKeyCode: UInt16 {
        switch self {
        case .up: MacKeyCode.up
        case .left: MacKeyCode.left
        case .down: MacKeyCode.down
        case .right: MacKeyCode.right
        }
    }

    var terminalBytes: String {
        switch self {
        case .up: "\u{1B}[A"
        case .down: "\u{1B}[B"
        case .right: "\u{1B}[C"
        case .left: "\u{1B}[D"
        }
    }
}
