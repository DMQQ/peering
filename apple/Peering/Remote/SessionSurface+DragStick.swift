import PeeringKit
import RemoteCore
import SwiftUI

extension SessionSurface {
    private static let stickDiameter: CGFloat = 104
    private static let knobDiameter: CGFloat = 44
    private static let stickLinger: Duration = .seconds(5)

    /// Between the landscape rails a finger works the picture as a trackpad: it drags the pointer and clicks where the pointer is.
    var worksAsTrackpad: Bool {
        pictureSideInsets != nil && interactionMode.tapsReachTheMac && !model.isShowingMosaic
    }

    func clickTarget(_ point: CGPoint) -> NormalizedPoint? {
        worksAsTrackpad ? remoteCursor : normalized(point)
    }

    func moveDragStick(origin: CGPoint, finger: CGPoint?) {
        guard worksAsTrackpad else { return }
        let stick = DragStick(origin: origin, finger: finger, travel: (Self.stickDiameter - Self.knobDiameter) / 2)
        withAnimation(Motion.tap) { dragStick = stick }
    }

    var dragStickLayer: some View {
        ZStack {
            if let dragStick, worksAsTrackpad {
                Circle()
                    .fill(.white.opacity(0.10))
                    .overlay(Circle().strokeBorder(.white.opacity(0.30), lineWidth: 1.5))
                    .frame(width: Self.stickDiameter, height: Self.stickDiameter)
                    .overlay {
                        Circle()
                            .fill(.white.opacity(0.45))
                            .frame(width: Self.knobDiameter, height: Self.knobDiameter)
                            .offset(dragStick.knob)
                    }
                    .position(dragStick.origin)
                    .transition(.opacity)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: dragStick) {
            guard dragStick?.isHeld == false else { return }
            try? await Task.sleep(for: Self.stickLinger)
            guard !Task.isCancelled else { return }
            withAnimation(Motion.settle) { dragStick = nil }
        }
    }
}
