import CoreGraphics

/// The frozen picture that covers a switch of screen or window while the Mac answers: where it is drawn and where it is going.
public struct PictureStill: Equatable, Sendable {
    public private(set) var viewport: PictureViewport
    public private(set) var hasArrived: Bool

    private let from: PictureViewport
    private let to: PictureViewport
    private var elapsed = 0.0

    static let response = 0.24
    static let damping = 0.84
    static let duration = response * 1.6

    init(from: PictureViewport, to: PictureViewport) {
        self.from = from
        self.to = to
        viewport = from
        hasArrived = from == to
    }

    mutating func step(by seconds: Double) {
        guard !hasArrived else { return }
        elapsed += seconds
        guard elapsed < Self.duration else {
            viewport = to
            hasArrived = true
            return
        }
        let progress = CGFloat(Self.progress(at: elapsed))
        viewport = PictureViewport(
            zoom: from.zoom + (to.zoom - from.zoom) * progress,
            pan: CGSize(
                width: from.pan.width + (to.pan.width - from.pan.width) * progress,
                height: from.pan.height + (to.pan.height - from.pan.height) * progress
            )
        )
    }

    /// The spring's own solution: the movement is a layer transform written per frame, so the curve is evaluated, not handed to SwiftUI.
    static func progress(at time: Double) -> Double {
        guard time > 0 else { return 0 }
        let omega = 2 * Double.pi / response
        let damped = omega * (1 - damping * damping).squareRoot()
        return 1 - exp(-damping * omega * time) * (cos(damped * time) + damping * omega / damped * sin(damped * time))
    }
}

extension PictureViewportMachine {
    public mutating func moveStill(from: PictureViewport, to: PictureViewport) {
        still = PictureStill(from: from, to: to)
    }

    public mutating func holdStill(at viewport: PictureViewport) {
        still = PictureStill(from: viewport, to: viewport)
    }

    public mutating func dropStill() {
        still = nil
    }
}
