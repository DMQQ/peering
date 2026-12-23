import PeeringKit
import RemoteCore
import SwiftUI
import UIKit

/// The other thumb's mouse while the stick is up: two buttons that stay down as long as they are held, and a wheel between them.
struct StickMouse: View {
    var press: (MouseButton, Bool) -> Void
    var scroll: (Int) -> Void

    static let size = CGSize(width: 108, height: 86)
    private static let wheelSize = CGSize(width: 20, height: 48)

    private var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: 48, bottomLeadingRadius: 18, bottomTrailingRadius: 18, topTrailingRadius: 48, style: .continuous)
    }

    var body: some View {
        HStack(spacing: 1) {
            StickMouseButton(label: String(localized: "Left click")) { press(.left, $0) }
            StickMouseButton(label: String(localized: "Right click")) { press(.right, $0) }
        }
        .overlay {
            // The seam between the buttons, under the wheel.
            Rectangle()
                .fill(.white.opacity(0.18))
                .frame(width: 1)
                .allowsHitTesting(false)
        }
        .overlay(alignment: .top) {
            StickMouseWheel(size: Self.wheelSize, scroll: scroll)
                .padding(.top, 16)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .clipShape(shape)
        .glassSurface(in: shape)
    }
}

private struct StickMouseButton: View {
    let label: String
    var changed: (Bool) -> Void

    /// Reset by the system when a touch is cancelled too, so a button cannot be left down on the Mac.
    @GestureState private var isHeld = false

    var body: some View {
        Color.white.opacity(isHeld ? 0.22 : 0.001)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).updating($isHeld) { _, held, _ in held = true })
            .onChange(of: isHeld) { _, held in changed(held) }
            .onDisappear { if isHeld { changed(false) } }
            .sensoryFeedback(.impact(weight: .light), trigger: isHeld)
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction {
                changed(true)
                changed(false)
            }
    }
}

private struct StickMouseWheel: View {
    let size: CGSize
    var scroll: (Int) -> Void

    /// Finger travel to one notch.
    private static let notch: CGFloat = 12

    /// Between one ridge and the next.
    private static let ridgeGap: CGFloat = 8

    @State private var notchesSent = 0
    @State private var travel: CGFloat = 0
    @GestureState private var isScrolling = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Capsule()
            .fill(Color.black.opacity(0.55))
            .overlay {
                // The ridges roll with the finger, as the rim of a real wheel does; one past each end covers the gap they leave.
                VStack(spacing: Self.ridgeGap - 2) {
                    ForEach(0..<8, id: \.self) { _ in
                        Capsule().fill(.white.opacity(isScrolling ? 0.9 : 0.55)).frame(width: size.width - 10, height: 2)
                    }
                }
                .offset(y: travel.truncatingRemainder(dividingBy: Self.ridgeGap))
                .frame(width: size.width, height: size.height)
                .clipShape(Capsule())
            }
            .overlay(Capsule().strokeBorder(isScrolling ? ColorPalette.accent : .white.opacity(0.3), lineWidth: 1))
            .frame(width: size.width, height: size.height)
            .scaleEffect(isScrolling && !reduceMotion ? 1.3 : 1)
            .animation(Motion.tap, value: isScrolling)
            .contentShape(Rectangle().inset(by: -10))
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($isScrolling) { _, scrolling, _ in scrolling = true }
                    .onChanged { value in
                        travel = value.translation.height
                        let notches = Int(value.translation.height / Self.notch)
                        guard notches != notchesSent else { return }
                        scroll(notches - notchesSent)
                        notchesSent = notches
                    }
                    .onEnded { _ in notchesSent = 0 }
            )
            .onChange(of: isScrolling) { _, scrolling in if !scrolling { notchesSent = 0 } }
            .sensoryFeedback(.selection, trigger: notchesSent)
            .accessibilityElement()
            .accessibilityLabel(String(localized: "Scroll the Mac"))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: scroll(-1)
                case .decrement: scroll(1)
                @unknown default: break
                }
            }
    }
}
