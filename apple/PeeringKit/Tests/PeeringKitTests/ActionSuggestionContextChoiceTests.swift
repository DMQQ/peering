import CoreGraphics
import PeeringKit
import RemoteCore
import Testing

struct ActionSuggestionContextChoiceTests {
    private let frontmost = FrontmostApp(name: "Safari", bundleIdentifier: "com.apple.Safari", windowTitle: "Start Page")

    private func descriptor(_ kind: CaptureSourceDescriptor.Kind, title: String, subtitle: String? = nil) -> CaptureSourceDescriptor {
        let source: CaptureSource = switch kind {
        case .display: .display(1)
        case .application: .application(42)
        case .window: .window(7)
        }
        return CaptureSourceDescriptor(
            kind: kind,
            title: title,
            subtitle: subtitle,
            bundleIdentifier: kind == .display ? nil : "com.apple.dt.Xcode",
            source: source,
            pixelSize: CGSize(width: 100, height: 100)
        )
    }

    @Test func watchedWindowWinsOverTheFrontmostApp() {
        let context = ActionSuggestionContext.choose(
            watched: descriptor(.window, title: "Peering.xcodeproj", subtitle: "Xcode"),
            frontmost: frontmost,
            isTyping: false
        )
        #expect(context?.applicationName == "Xcode")
        #expect(context?.bundleID == "com.apple.dt.Xcode")
        #expect(context?.windowTitle == "Peering.xcodeproj")
    }

    @Test func watchedApplicationWinsOverTheFrontmostApp() {
        let context = ActionSuggestionContext.choose(watched: descriptor(.application, title: "Xcode"), frontmost: frontmost, isTyping: true)
        #expect(context?.applicationName == "Xcode")
        #expect(context?.windowTitle == nil)
        #expect(context?.isTyping == true)
    }

    @Test func aWatchedDisplayFallsBackToTheFrontmostApp() {
        let context = ActionSuggestionContext.choose(watched: descriptor(.display, title: "Built-in"), frontmost: frontmost, isTyping: false)
        #expect(context?.applicationName == "Safari")
        #expect(context?.bundleID == "com.apple.Safari")
        #expect(context?.windowTitle == "Start Page")
    }

    @Test func noSourceFallsBackToTheFrontmostApp() {
        let context = ActionSuggestionContext.choose(watched: nil, frontmost: frontmost, isTyping: false)
        #expect(context?.applicationName == "Safari")
    }

    @Test func aDisplayWithNothingReportedHasNoContext() {
        #expect(ActionSuggestionContext.choose(watched: descriptor(.display, title: "Built-in"), frontmost: nil, isTyping: false) == nil)
    }

    @Test func aFrontmostAppWithoutANameUsesItsBundleID() {
        let bare = FrontmostApp(name: nil, bundleIdentifier: "com.example.Tool")
        #expect(ActionSuggestionContext.choose(watched: nil, frontmost: bare, isTyping: false)?.applicationName == "com.example.Tool")
        #expect(ActionSuggestionContext.choose(watched: nil, frontmost: FrontmostApp(name: nil, bundleIdentifier: nil), isTyping: false) == nil)
    }
}
