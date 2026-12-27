import RemoteCore

/// A command the Mac posts as pointer or keyboard input. Only ``HostCommandRoute`` makes one, so holding one means the command was routed to the input gate.
public struct InputCommand: Sendable, Equatable {
    /// What is posted, with all it is posted from. The injector switches over these and nothing else.
    public enum Event: Sendable, Equatable {
        case pointerMove(to: NormalizedPoint)
        case joystickMove(dx: Double, dy: Double)
        case buttonDown(MouseButton)
        case buttonUp(MouseButton)
        case scroll(dx: Double, dy: Double)
        case keyDown(keyCode: UInt16, modifiers: Modifiers)
        case keyUp(keyCode: UInt16, modifiers: Modifiers)
        case text(String)
    }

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

    public let event: Event

    init(_ event: Event) {
        self.event = event
    }

    public var kind: Kind {
        switch event {
        case .pointerMove: .pointerMove
        case .joystickMove: .joystickMove
        case .buttonDown: .buttonDown
        case .buttonUp: .buttonUp
        case .scroll: .scroll
        case .keyDown: .keyDown
        case .keyUp: .keyUp
        case .text: .text
        }
    }

    /// As the phone sent it, for the rules that are asked about a command from either side of the routing.
    public var command: RemoteCommand {
        switch event {
        case .pointerMove(let point): .mouseMove(to: point)
        case .joystickMove(let dx, let dy): .joystickMove(dx: dx, dy: dy)
        case .buttonDown(let button): .mouseDown(button: button)
        case .buttonUp(let button): .mouseUp(button: button)
        case .scroll(let dx, let dy): .scroll(dx: dx, dy: dy)
        case .keyDown(let keyCode, let modifiers): .keyDown(keyCode: keyCode, modifiers: modifiers)
        case .keyUp(let keyCode, let modifiers): .keyUp(keyCode: keyCode, modifiers: modifiers)
        case .text(let text): .textInput(text)
        }
    }
}
