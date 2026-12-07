import Foundation
import RemoteCore

extension ActionSuggestionContext {
    /// The watched application or window when that is what the picture shows, since it is what the person sees; otherwise the app the Mac reports in front, if any.
    public static func choose(
        watched source: CaptureSourceDescriptor?,
        frontmost: FrontmostApp?,
        isTyping: Bool
    ) -> ActionSuggestionContext? {
        if let source, source.kind == .application {
            return ActionSuggestionContext(applicationName: source.title, bundleID: source.bundleIdentifier, windowTitle: nil, isTyping: isTyping)
        }
        if let source, source.kind == .window {
            return ActionSuggestionContext(
                applicationName: source.subtitle ?? source.title,
                bundleID: source.bundleIdentifier,
                windowTitle: source.title,
                isTyping: isTyping
            )
        }
        guard let frontmost, let name = frontmost.name ?? frontmost.bundleIdentifier, !name.isEmpty else { return nil }
        return ActionSuggestionContext(
            applicationName: name,
            bundleID: frontmost.bundleIdentifier,
            windowTitle: frontmost.windowTitle,
            isTyping: isTyping
        )
    }
}
