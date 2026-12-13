/// Where a file the Mac offered is, for the card that shows it. Read from the inbox and the download the phone already tracks, so the card holds no state of its own.
public enum ReceivedFileStage: Equatable, Sendable {
    /// Waiting for Save or Not now.
    case offered
    case fetching(progress: String?)
    case failed(reason: String)
    /// On the phone, for the share sheet to hand on.
    case saved

    /// A finished file wins over a failure left from an earlier try; before Save, the download slot belongs to the Files screen and says nothing about this offer.
    public init(accepted: Bool, finished: Bool, failure: String?, progress: String?) {
        guard accepted else {
            self = .offered
            return
        }
        if finished {
            self = .saved
        } else if let failure {
            self = .failed(reason: failure)
        } else {
            self = .fetching(progress: progress)
        }
    }
}
