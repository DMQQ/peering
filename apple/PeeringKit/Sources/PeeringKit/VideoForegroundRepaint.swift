import Foundation

/// What to do with the display layer when the app comes back to the front: iOS empties it in the background, and a Mac with a still screen sends nothing to fill it again.
public enum VideoForegroundRepaint {
    public enum Action: Equatable, Sendable {
        case nothing
        /// The decoder survived, so the picture it last took is handed to it again.
        case repeatLastFrame
        /// The layer failed while away: it is flushed and started again from the last keyframe, the only frame a decoder can start from.
        case restartFromKeyframe
    }

    /// A failed layer takes nothing but a keyframe, and none of a stream reconfigured while away, whose own keyframe is coming.
    public static func action(rendererFailed: Bool, hasLastFrame: Bool, hasKeyframe: Bool, streamIsLive: Bool) -> Action {
        if rendererFailed { return hasKeyframe && streamIsLive ? .restartFromKeyframe : .nothing }
        return hasLastFrame ? .repeatLastFrame : .nothing
    }
}
