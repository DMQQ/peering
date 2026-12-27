import Foundation

extension ClientSession {
    /// Does nothing: the picture rides the session's own connection, which follows the network by itself. Kept because the app still calls it.
    public func retryVideoAfterNetworkChange() {}
}
