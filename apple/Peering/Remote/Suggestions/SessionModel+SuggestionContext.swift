import PeeringKit
import RemoteCore

extension SessionModel {
    /// The app being watched, from the catalogue: a window source carries its title and its app's name. `nil` when a whole display is shown, since the phone is not told which app is frontmost then.
    var suggestionContext: ActionSuggestionContext? {
        guard ActionSuggester.isEnabled, let activeSourceID,
              let source = catalog?.all.first(where: { $0.id == activeSourceID })
        else { return nil }
        switch source.kind {
        case .application:
            return ActionSuggestionContext(applicationName: source.title, bundleID: source.bundleIdentifier, windowTitle: nil, isTyping: showKeyboard)
        case .window:
            return ActionSuggestionContext(applicationName: source.subtitle ?? source.title, bundleID: source.bundleIdentifier, windowTitle: source.title, isTyping: showKeyboard)
        case .display:
            return nil
        }
    }
}
