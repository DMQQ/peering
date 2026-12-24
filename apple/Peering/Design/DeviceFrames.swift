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

