import PeeringKit
import RemoteCore

extension SessionModel {
    /// The app the person is working in: the watched application or window, otherwise the one the Mac reports in front.
    var shownApplication: ActionSuggestionContext? {
        let source = activeSourceID.flatMap { id in catalog?.all.first { $0.id == id } }
        let focus = activeSession?.macFocus
        return ActionSuggestionContext.choose(
            watched: source,
            frontmost: focus?.frontmostApp,
            isTyping: showKeyboard || focus?.textFieldFocused == true
        )
    }

    var suggestionContext: ActionSuggestionContext? {
        ActionSuggester.isEnabled ? shownApplication : nil
    }
}
