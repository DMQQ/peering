import SwiftUI

/// One screen of the first-run story: a real photograph, and the few words that go with it.
struct OnboardingStep: Identifiable {
    let id: Int
    /// An image in the asset catalog. The shipped photographs replace the files of the same name; nothing else changes.
    let photo: String
    let title: String
    let body: String
    /// A bundled clip that plays over the picture. The picture is its first frame, so nothing jumps when it starts.
    var clip: String? = nil
    /// What floats on the photograph.
    var chips: [OnboardingChips.Chip] = []
    var offersMacDownload = false

    static let all: [OnboardingStep] = [
        OnboardingStep(
            id: 0,
            photo: "OnboardingCouch",
            title: String(localized: "Your Mac. Wherever you are."),
            body: String(localized: "Your Mac's screen, live on your iPhone. Stand it up beside you or take it across town. A free Peering app on the Mac does the sharing."),
            chips: [
                .init(symbol: "wifi", text: String(localized: "Same Wi-Fi")),
                .init(symbol: "arrow.left.arrow.right", text: String(localized: "Peer to peer")),
                .init(symbol: "network", text: String(localized: "Tailscale")),
                .init(symbol: "antenna.radiowaves.left.and.right", text: String(localized: "Relay")),
            ]
        ),
        OnboardingStep(
            id: 1,
            photo: "OnboardingClipDesk",
            title: String(localized: "Your Mac, in your hands"),
            body: String(localized: "Hold your iPhone sideways for a bigger picture, with your apps on one side and keys on the other. Tap, type, scroll and zoom."),
            clip: "StepDesk",
            chips: [
                .init(symbol: "hand.tap", text: String(localized: "Tap, type, scroll, zoom")),
                .init(symbol: "rectangle.on.rectangle", text: String(localized: "Any app or display")),
            ]
        ),
        OnboardingStep(
            id: 2,
            photo: "OnboardingClipAgents",
            title: String(localized: "Agents and terminals, too"),
            body: String(localized: "Read what your coding agent did and reply from your iPhone. Its permission prompts reach your Lock Screen too."),
            clip: "StepAgents",
            chips: [
                .init(symbol: "terminal", text: String(localized: "Reply from your iPhone")),
                .init(symbol: "bell.badge", text: String(localized: "Approve from the Lock Screen")),
            ]
        ),
        OnboardingStep(
            id: 3,
            photo: "OnboardingClipUnlock",
            title: String(localized: "Unlock it with Face ID"),
            body: String(localized: "A locked Mac opens from your iPhone. Everything between them is encrypted end to end, and there is no account."),
            clip: "StepUnlock",
            chips: [
                .init(symbol: "lock", text: String(localized: "End to end encrypted")),
                .init(symbol: "person.crop.circle.badge.xmark", text: String(localized: "No account")),
            ]
        ),
        OnboardingStep(
            id: 4,
            photo: "OnboardingTravel",
            title: String(localized: "Pair once with six digits"),
            body: String(localized: "Your Mac shows a code, you type it on your iPhone, and Peering remembers it. Next time you reconnect without pairing again."),
            chips: [
                .init(symbol: "number", text: String(localized: "Six digit code")),
                .init(symbol: "arrow.triangle.2.circlepath", text: String(localized: "Reconnects without pairing")),
            ]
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
