/// Something the host turns on for the phones and has to take back.
///
/// The cases are in the order they are undone, which is the only place that order is written:
/// - A quit leaves the server running (a goodbye would stop the phones retrying a Mac that is back in seconds), so what a stop would have taken down inside it is named here piece by piece. The routines first, so none starts a tool after the tools were signalled; the tools and shells before the close, which waits; the sleep setting before anything that waits, as the only state here that survives a reboot.
/// - The close of the connections after the dark panel and the enlarged display are given back: it waits on the server's queues, and a quit cut short in that wait would leave a person at the Mac with no picture until the next launch. A stop gives them back before its server goes too.
/// - The displays last: taking one down waits on the window server and can time out, and a held key, a dark panel or a phone still to be told must not be kept behind that.
public enum SessionEffect: CaseIterable, Sendable {
    case routineScheduler
    /// The command line tools the chats run.
    case agentProcesses
    /// Idle sleep held off while a chat's tool works. The tools run on with no phone connected and die with the server without saying they went idle.
    case agentIdleSleepAssertion
    case terminalShells
    /// `pmset disablesleep`, where this app turned it on. It outlives the process.
    case sleepDisabledClaim

    /// A display drawn larger while a phone watches it.
    case largerText
    /// The poll that tells the phones the screen is locked, asleep or gone.
    case screenWatch
    /// The text focus, frontmost app and pointer watchers, and the pointer's report after a joystick settles.
    case inputWatchers
    case sourceThumbnails
    /// A key, button or modifier a phone pressed and has not let go, in the injector or still in the gate.
    case heldInput
    case displaySleepAssertion
    /// Dimmed and covered displays. The dimming is written to disk and can be owed from a run before this one.
    case privacyMode
    /// The last source counted, so the next session's first source is not counted as a change.
    case captureSourceCount
    /// The QUIC connections, closed with a wait so the phones see the end. The server's own, and only a quit closes them by name.
    case connections
    /// Displays made at a phone's request, one still being made included.
    case virtualDisplays

    /// Whether it is on for the phones, and so goes when the last of them does. The rest belong to the process: a stop takes them down with the server itself, and only a quit undoes them by name.
    var endsWithTheLastClient: Bool {
        switch self {
        case .routineScheduler, .agentProcesses, .agentIdleSleepAssertion, .terminalShells, .sleepDisabledClaim, .connections:
            false
        case .largerText, .screenWatch, .inputWatchers, .sourceThumbnails, .heldInput,
             .displaySleepAssertion, .privacyMode, .captureSourceCount, .virtualDisplays:
            true
        }
    }
}

/// Which session effects are on, and what each ending has to undo. On means the host turned it on since it was last undone: something switched off another way is still listed, and its undo finds nothing to do.
public struct SessionEffects: Sendable, Equatable {
    public enum EndReason: Sendable, CaseIterable {
        case lastClientLeft
        case hostStopped
        case quit
    }

    /// What a run before this one can have left on. Each is written to disk, so it is owed from launch, before any phone connects.
    public static let owedFromAnEarlierRun: Set<SessionEffect> = [.sleepDisabledClaim, .largerText, .privacyMode]

    /// What a quit undoes whether or not it is listed. A phone's key goes down from the network queue as soon as its session is admitted, and the connect that lists it may still be waiting for the main actor when the quit runs.
    public static let undoneAtQuitUnlisted: Set<SessionEffect> = [.heldInput]

    public private(set) var on: Set<SessionEffect>

    public init(on: Set<SessionEffect> = []) {
        self.on = on
    }

    public mutating func turnOn(_ effects: Set<SessionEffect>) {
        on.formUnion(effects)
    }

    /// What is on and ends for this reason, in the order to undo it. Nothing is taken off here: an undo can fail (a display still leaving the screen), so the host says when one is done.
    public func toUndo(for reason: EndReason) -> [SessionEffect] {
        let owed = reason == .quit ? on.union(Self.undoneAtQuitUnlisted) : on
        return SessionEffect.allCases.filter { owed.contains($0) && Self.ends($0, for: reason) }
    }

    public mutating func turnedOff(_ effect: SessionEffect) {
        on.remove(effect)
    }

    private static func ends(_ effect: SessionEffect, for reason: EndReason) -> Bool {
        switch reason {
        case .lastClientLeft, .hostStopped: effect.endsWithTheLastClient
        case .quit: true
        }
    }
}
