import SwiftUI

/// One screen of the first-run story: a real photograph, and the few words that go with it.
struct OnboardingStep: Identifiable {
    let id: Int
    /// An image in the asset catalog. The shipped photographs replace the files of the same name; nothing else changes.
    let photo: String
    let title: String
    let body: String
    var offersMacDownload = false

    static let all: [OnboardingStep] = [
        OnboardingStep(
            id: 0,
            photo: "OnboardingCouch",
            title: String(localized: "Your Mac. Wherever you are."),
            body: String(localized: "See and control your Mac from this iPhone. A free Peering app on the Mac does the sharing, so you install it there once.")
        ),
        OnboardingStep(
            id: 1,
            photo: "OnboardingDesk",
            title: String(localized: "Your Mac, under your fingers"),
            body: String(localized: "Tap, type, scroll, zoom, use shortcuts, or steer the pointer with a finger. Switch to View only when you just want to watch.")
        ),
        OnboardingStep(
            id: 2,
            photo: "OnboardingTravel",
            title: String(localized: "Pair once. Stay connected."),
            body: String(localized: "Choose your Mac, compare the six-digit code, and Peering remembers it. Next time, reconnect nearby or from another network without pairing again.")
        ),
        OnboardingStep(
            id: 3,
            photo: "OnboardingMac",
            title: String(localized: "Add Peering to your Mac"),
            body: String(localized: "Your iPhone talks to a small free app on your Mac that shares its screen and turns your taps into clicks. Mac App Store apps are not allowed to control the whole computer, so it is a download instead, notarised by Apple, with public code."),
            offersMacDownload: true
        ),
    ]
}
