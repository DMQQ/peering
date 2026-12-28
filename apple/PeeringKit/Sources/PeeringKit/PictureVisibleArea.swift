import CoreGraphics

/// The part of the canvas a pointer or a caret being followed has to stay in: from under the chrome along the top to whatever stands over the foot of the picture.
public enum PictureVisibleArea {
    /// Where the picture stops being covered along the top. `chromeBottom` is the foot of the status pill and the session tabs, which float over the picture upright.
    /// Sideways the pill stands in a rail beside the picture: counted there, its foot left the upper part of the screen out of what was followed.
    public static func top(safeTop: CGFloat, chromeBottom: CGFloat?, isSideways: Bool) -> CGFloat {
        isSideways ? safeTop : max(safeTop, chromeBottom ?? 0)
    }

    /// Where the picture starts being covered at the foot: the top of an open sheet or the keyboard bar (`coverTop`), or of the dock floating over the picture, whichever is higher.
    /// The dock is asked about separately because the frame it reported outlives it.
    public static func bottom(canvasHeight: CGFloat, coverTop: CGFloat?, dockTop: CGFloat?, dockIsShowing: Bool) -> CGFloat {
        let edges = [coverTop, dockIsShowing ? dockTop : nil].compactMap { $0 }.filter { $0 > 0 && $0 < canvasHeight }
        return edges.min() ?? canvasHeight
    }
}
