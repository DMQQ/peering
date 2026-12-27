import RemoteCore

/// The cover a relaunch opens on while the last Mac is put back: the reconnecting screen over the whole app, up before there is a session to tell it.
public enum RelaunchCover {
    public enum Outcome: Equatable, Sendable {
        case underWay
        case ready
        case failed(String)
    }

    /// A failed attempt that is being retried is still the reconnect; only a failure with nothing behind it ends the relaunch.
    public static func outcome(phase: ClientSession.Phase, isBeingPutBack: Bool) -> Outcome {
        switch phase {
        case .ready: .ready
        case .failed(let message): isBeingPutBack ? .underWay : .failed(message)
        default: .underWay
        }
    }

    /// The cap is for a Mac that has not answered at all, so a dead one cannot hold the app on a loading screen. Once an attempt has failed the cover is telling retries the person can end, or a failure they have yet to read, and it stays for them.
    public static func leavesAtCap(failureIsShown: Bool, attempt: Int) -> Bool {
        !failureIsShown && attempt == 0
    }

    /// The cover ticks its last step and says the session is back only over a picture, or in a mode that draws none. One that gave up waiting leaves as it is: the session under it is on the same screen and tells the rest, so the finish is never played twice or ahead of the picture.
    public static func playsFinish(pictureHasArrived: Bool, drawsNoPicture: Bool) -> Bool {
        pictureHasArrived || drawsNoPicture
    }
}
