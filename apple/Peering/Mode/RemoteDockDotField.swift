import PeeringKit
import SwiftUI

/// The pad's texture: a field of small dots under a slow drifting swell, which bulge and brighten around each finger and send a ripple out where a touch lands.
struct RemoteDockDotField: View {
    let touches: [CGPoint]
    /// Where the latest touch landed and when; each new one sends a ring out.
    let ripple: RemoteDockRipple?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var swell = PadSwell(shownAt: .now)

    private static let spacing: CGFloat = 14
    private static let reach: CGFloat = 90
    private static let rippleSeconds = 0.7
    private static let rippleSpeed: CGFloat = 420

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || swell.isAtRest)) { timeline in
            Canvas { context, size in
                draw(in: &context, size: size, now: timeline.date)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: touches.isEmpty) { _, isEmpty in swell.touched(!isEmpty, at: .now) }
        .onChange(of: ripple?.start) { swell.pressed(at: .now) }
        .task(id: swell.restsAt) {
            guard let due = swell.restsAt else { return }
            do { try await Task.sleep(for: .seconds(max(0, due.timeIntervalSinceNow))) } catch { return }
            swell.settle(at: max(.now, due))
        }
    }

    private func draw(in context: inout GraphicsContext, size: CGSize, now: Date) {
        let columns = Int(size.width / Self.spacing)
        let rows = Int(size.height / Self.spacing)
        let insetX = (size.width - CGFloat(columns) * Self.spacing) / 2 + Self.spacing / 2
        let insetY = (size.height - CGFloat(rows) * Self.spacing) / 2 + Self.spacing / 2
        let time = reduceMotion ? 0 : now.timeIntervalSinceReferenceDate
        // A pad at rest is an even field at the swell's middle, so fading to it changes no dot's average.
        let strength = reduceMotion ? 1 : swell.strength(at: now)
        for row in 0..<rows {
            for column in 0..<columns {
                let center = CGPoint(x: insetX + CGFloat(column) * Self.spacing, y: insetY + CGFloat(row) * Self.spacing)
                let wave = 0.5 + 0.5 * strength * sin(time * 1.1 - Double(center.x + center.y * 0.6) * 0.018)
                let lift = max(closeness(of: center), rippleLift(at: center, now: now))
                let radius = 1.1 + CGFloat(wave) * 0.35 + lift * 2.2
                let dot = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
                let opacity = 0.17 + wave * 0.1 + Double(lift) * 0.58
                context.fill(Path(ellipseIn: dot), with: .color(.white.opacity(opacity)))
            }
        }
    }

    /// 1 under a finger, falling smoothly to 0 at `reach` from the nearest one.
    private func closeness(of point: CGPoint) -> CGFloat {
        touches.map { Self.falloff(hypot(point.x - $0.x, point.y - $0.y), width: Self.reach) }.max() ?? 0
    }

    /// A ring travelling out from where the last touch landed, fading as it goes.
    private func rippleLift(at point: CGPoint, now: Date) -> CGFloat {
        guard !reduceMotion, let ripple else { return 0 }
        let age = now.timeIntervalSince(ripple.start)
        guard age < Self.rippleSeconds else { return 0 }
        let radius = CGFloat(age) * Self.rippleSpeed
        let distance = abs(hypot(point.x - ripple.point.x, point.y - ripple.point.y) - radius)
        return Self.falloff(distance, width: 22) * CGFloat(1 - age / Self.rippleSeconds) * 0.7
    }

    private static func falloff(_ distance: CGFloat, width: CGFloat) -> CGFloat {
        guard distance < width else { return 0 }
        let t = 1 - distance / width
        return t * t * (3 - 2 * t)
    }
}

struct RemoteDockRipple {
    let point: CGPoint
    let start: Date
}

#if DEBUG
#Preview("Idle pad") {
    RemoteDockDotField(touches: [], ripple: nil)
        .frame(height: 260)
        .background(ColorPalette.backdrop)
        .preferredColorScheme(.dark)
}

#Preview("Two fingers, one ripple") {
    RemoteDockDotField(
        touches: [CGPoint(x: 120, y: 110), CGPoint(x: 230, y: 150)],
        ripple: RemoteDockRipple(point: CGPoint(x: 120, y: 110), start: .now)
    )
    .frame(height: 260)
    .background(ColorPalette.backdrop)
    .preferredColorScheme(.dark)
}
#endif
