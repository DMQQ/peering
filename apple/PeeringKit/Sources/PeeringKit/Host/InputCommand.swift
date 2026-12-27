import RemoteCore

/// A command the Mac posts as pointer or keyboard input, with what kind of input it is. Only ``HostCommandRoute`` makes one, so holding one means the command was routed to the input gate.
public struct InputCommand: Sendable, Equatable {
    public enum Kind: Sendable, Equatable, CaseIterable {
        case pointerMove, joystickMove, buttonDown, buttonUp, scroll, keyDown, keyUp, text

        /// Input that means to act on the window. A pointer moving over it does not, so looking around
        /// a window on another desktop leaves the Mac where it is.
        public var startsInteraction: Bool {
            switch self {
            case .buttonDown, .scroll, .keyDown, .text: true
            case .pointerMove, .joystickMove, .buttonUp, .keyUp: false
            }
        }

        /// Not scrolling, which goes to whatever is under the pointer wherever the keyboard is.
        public var needsFocus: Bool {
            switch self {
            case .buttonDown, .keyDown, .text: true
            case .pointerMove, .joystickMove, .buttonUp, .scroll, .keyUp: false
            }
        }

        public var isTyping: Bool {
            switch self {
            case .keyDown, .text: true
            case .pointerMove, .joystickMove, .buttonDown, .buttonUp, .scroll, .keyUp: false
            }
        }
    }

    public let command: RemoteCommand
    public let kind: Kind

    init(_ command: RemoteCommand, _ kind: Kind) {
        self.command = command
        self.kind = kind
    }
}
