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
            body: String(localized: "Your Mac's screen, live on your iPhone. Stand it up beside you or take it across town. A free Peering app on the Mac does the sharing.")
        ),
        OnboardingStep(
            id: 1,
            photo: "OnboardingDesk",
            title: String(localized: "Your Mac, in your hands"),
            body: String(localized: "Hold your iPhone sideways for a bigger picture, with your apps on one side and keys on the other. Tap, type, scroll and zoom.")
        ),
        OnboardingStep(
            id: 2,
            photo: "OnboardingAgents",
            title: String(localized: "Agents and terminals, too"),
            body: String(localized: "Read what your coding agent did and reply from your iPhone. Its permission prompts reach your Lock Screen too.")
        ),
        OnboardingStep(
            id: 3,
            photo: "OnboardingPrivate",
            title: String(localized: "Unlock it with Face ID"),
            body: String(localized: "A locked Mac opens from your iPhone. Everything between them is encrypted end to end, and there is no account.")
        ),
        OnboardingStep(
            id: 4,
            photo: "OnboardingTravel",
            title: String(localized: "Pair once with six digits"),
            body: String(localized: "Your Mac shows a code, you type it on your iPhone, and Peering remembers it. Next time you reconnect without pairing again.")
        ),
        OnboardingStep(
            id: 5,
            photo: "OnboardingMac",
            title: String(localized: "Add Peering to your Mac"),
            body: String(localized: "Your iPhone talks to a small free app on your Mac that shares its screen and turns your taps into clicks. Mac App Store apps are not allowed to control the whole computer, so it is a download instead, notarised by Apple, with public code."),
            offersMacDownload: true
        ),
    ]
}
