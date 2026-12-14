import PeeringKit
import StoreKit
import SwiftUI
import UIKit

extension OnboardingView {
    static let pages: [Page] = [
        Page(
            content: .feature(icon: "hand.point.up.left", screenshot: "AppControls"),
            title: String(localized: "Your Mac, under your fingers"),
            body: """
                Tap, type, scroll, zoom, use shortcuts, or steer the pointer with the joystick. \
                Switch to View only when you just want to watch.
                """
        ),
        Page(
            content: .feature(icon: "wifi", screenshot: "AppConnect"),
            title: String(localized: "Pair once. Stay connected."),
            body: """
                Choose your Mac, compare the six-digit code, and Peering remembers it. Next time, \
                reconnect nearby or from another network without pairing again.
                """
        ),
        Page(
            content: .feature(icon: "point.3.connected.trianglepath.dotted"),
            title: String(localized: "Away from home? Use Tailscale"),
            body: String(localized: """
                Install Tailscale on your Mac and on your iPhone, then sign in with your own \
                account. Peering connects through your private network, and it is free.
                """)
        ),
        Page(
            content: .feature(icon: "point.3.connected.trianglepath.dotted"),
            title: String(localized: "Away from home? Use Tailscale."),
            body: String(localized: "Install Tailscale on your Mac and your iPhone and sign in with your own account. Peering connects through it for free, with no relay time used.")
        ),
        // Just before the plans: installing the Mac half is the step people missed most, so it is the last thing they read before the offer.
        Page(
            content: .feature(icon: "macwindow", screenshot: "AppMac"),
            title: String(localized: "Add Peering to your Mac"),
            body: """
                Your iPhone talks to a small free app on your Mac that shares its screen and turns \
                your taps into clicks. Mac App Store apps are not allowed to control the whole \
                computer, so it is a download instead, notarised by Apple, with public code.
                """,
            device: .mac(companion: "AppConnect")
        ),
        Page(
            content: .plans,
            title: String(localized: "Start free. Go farther when you need."),
            body: """
                Use Peering on your own network for free, for as long as you like. Upgrade when \
                you want more relay time or the tools built for working away from your Mac.
                """
        )
    ]

    struct Page {
        let content: Content
        let title: String
        let body: String

        var device: Device = .phone

        enum Device {
            case phone
            case mac(companion: String)
        }

        enum Content {
            case feature(icon: String, screenshot: String? = nil, tabletScreenshot: String? = nil)
            case notification
            case plans

            var wordsAreHeld: Bool {
                switch self {
                case .feature, .notification: return true
                case .plans: return false
                }
            }
        }
    }
}
