/// Whether this connection's first picture has reached the screen. The renderer counts first frames for the app's whole
/// run, so a count above zero only meant some earlier session had a picture: a reconnect in the same run ended its
/// loading screen at once, seconds before the Mac's first frame.
public enum PictureArrival {
    /// `framesAtStart` is the count when the connection began; nil when that was never noted, which waits.
    public static func hasArrived(framesNow: Int, framesAtStart: Int?) -> Bool {
        guard let framesAtStart else { return false }
        return framesNow > framesAtStart
    }
}
