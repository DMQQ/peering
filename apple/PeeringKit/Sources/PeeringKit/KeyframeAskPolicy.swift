import Foundation

/// Whether the phone should ask the Mac for a keyframe. An app in the background cannot draw, so every frame is dropped and each drop asks again: the Mac then sends a stream of keyframes to a picture nobody can see. Picture in Picture is the one background surface that does draw.
public enum KeyframeAskPolicy {
    public static func mayAsk(appIsBackground: Bool, pictureInPictureIsActive: Bool) -> Bool {
        !appIsBackground || pictureInPictureIsActive
    }
}
