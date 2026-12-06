import PeeringKit
import StoreKit
import SwiftUI
import UIKit

enum PhoneStageMetrics {
    static var aspect: CGFloat { 603.0 / 1311.0 }

    /// A fraction of the screen, matching the site's ratio (10 over 290 points). A fixed border here rendered thicker than the site's identical device.
    static let bezel: CGFloat = 10.0 / 290.0

    /// The site's 46 and 37 points over its 310 and 290 point body and screen.
    static let bodyCorner: CGFloat = 0.148
    static let screenCorner: CGFloat = 0.128

    /// Black, as the front of an iPhone is: the screen reads as a hole in the black glass. A bright white band here read as a mount. Matches ``MacStageMetrics/lid``.
    static let body = Color.black
    static let rim = LinearGradient(
        colors: [.white.opacity(0.30), .white.opacity(0.08)],
        startPoint: .top,
        endPoint: .bottom
    )
    static let rimWidth: CGFloat = 1

    /// Solved in closed form: both limits are linear in screen height once the bezel is a fraction of it. The floor guards the zero-sized box of the first layout pass.
    static func screenHeight(in box: CGSize) -> CGFloat {
        let byHeight = box.height / (1 + 2 * aspect * bezel)
        let byWidth = box.width / (aspect * (1 + 2 * bezel))
        return max(min(byHeight, byWidth), 1)
    }
}

/// The one phone the tour holds up, built only at size one and scaled by the stage (see ``OnboardingView/stageLayout(in:)``), so it is never drawn small and scaled up. Proportions are the marketing site's mockup.
struct PhoneStage<Screen: View>: View {
    @ViewBuilder var screen: () -> Screen

    var body: some View {
        GeometryReader { proxy in
            // Both height and width are asked: a short, wide window runs off the edge on a height-only sum.
            let screenHeight = PhoneStageMetrics.screenHeight(in: proxy.size)

            PhoneDrawing(screenWidth: screenHeight * PhoneStageMetrics.aspect) { screen() }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

struct PhoneDrawing<Screen: View>: View {
    let screenWidth: CGFloat
    @ViewBuilder var screen: () -> Screen

    var body: some View {
        let screenHeight = screenWidth / PhoneStageMetrics.aspect
        let bezel = screenWidth * PhoneStageMetrics.bezel
        let bodyWidth = screenWidth + bezel * 2
        let bodyHeight = screenHeight + bezel * 2
        let body = RoundedRectangle(
            cornerRadius: bodyWidth * PhoneStageMetrics.bodyCorner,
            style: .continuous
        )

        body
            .fill(PhoneStageMetrics.body)
            .overlay {
                screen()
                    .frame(width: screenWidth, height: screenHeight)
                    .clipShape(
                        RoundedRectangle(
                            cornerRadius: screenWidth * PhoneStageMetrics.screenCorner,
                            style: .continuous
                        )
                    )
                    // The island is part of the phone, drawn here rather than expected in every screenshot.
                    .overlay(alignment: .top) {
                        Capsule()
                            .fill(.black)
                            .frame(width: screenWidth * 0.30, height: screenHeight * 0.038)
                            .padding(.top, screenHeight * 0.019)
                    }
            }
            .frame(width: bodyWidth, height: bodyHeight)
            .overlay {
                body.strokeBorder(PhoneStageMetrics.rim, lineWidth: PhoneStageMetrics.rimWidth)
            }
            .shadow(color: .black.opacity(0.55), radius: 22, y: 10)
    }
}

// MARK: - Tablet frame

/// Matched to the site's phone mockup in method: fractions of screen width. Based on a portrait iPad Pro 11-inch (834x1194 points), with a thinner bezel and gentler corners.
enum TabletStageMetrics {
    static var aspect: CGFloat { 834.0 / 1194.0 }

    static let bezel: CGFloat = 10.0 / 834.0

    static let bodyCorner: CGFloat = 0.068
    static let screenCorner: CGFloat = 0.056

    static let body = Color.black

    static func screenHeight(in box: CGSize) -> CGFloat {
        let byHeight = box.height / (1 + 2 * aspect * bezel)
        let byWidth = box.width / (aspect * (1 + 2 * bezel))
        return max(min(byHeight, byWidth), 1)
    }
}

struct TabletDrawing<Screen: View>: View {
    let screenWidth: CGFloat
    @ViewBuilder var screen: () -> Screen

    var body: some View {
        let screenHeight = screenWidth / TabletStageMetrics.aspect
        let bezel = screenWidth * TabletStageMetrics.bezel
        let bodyWidth = screenWidth + bezel * 2
        let bodyHeight = screenHeight + bezel * 2
        let bodyShape = RoundedRectangle(
            cornerRadius: bodyWidth * TabletStageMetrics.bodyCorner,
            style: .continuous
        )

        bodyShape
            .fill(TabletStageMetrics.body)
            .overlay {
                screen()
                    .frame(width: screenWidth, height: screenHeight)
                    .clipShape(
                        RoundedRectangle(
                            cornerRadius: screenWidth * TabletStageMetrics.screenCorner,
                            style: .continuous
                        )
                    )
            }
            .frame(width: bodyWidth, height: bodyHeight)
            .overlay {
                bodyShape.strokeBorder(PhoneStageMetrics.rim, lineWidth: PhoneStageMetrics.rimWidth)
            }
            .shadow(color: .black.opacity(0.55), radius: 22, y: 10)
    }
}

struct TabletStage<Screen: View>: View {
    @ViewBuilder var screen: () -> Screen

    var body: some View {
        GeometryReader { proxy in
            let screenHeight = TabletStageMetrics.screenHeight(in: proxy.size)
            TabletDrawing(screenWidth: screenHeight * TabletStageMetrics.aspect) { screen() }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
