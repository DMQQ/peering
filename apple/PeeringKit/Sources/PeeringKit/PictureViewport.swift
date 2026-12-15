import CoreGraphics

/// How the remote picture is framed on the phone: the user's zoom on top of the fit, and how far its centre is moved.
public struct PictureViewport: Equatable, Sendable {
    public var zoom: CGFloat
    public var pan: CGSize

    public init(zoom: CGFloat, pan: CGSize) {
        self.zoom = zoom
        self.pan = pan
    }
}
