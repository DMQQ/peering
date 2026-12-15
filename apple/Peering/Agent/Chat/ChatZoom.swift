import SwiftUI

extension EnvironmentValues {
    /// The namespace the Chats grid and the chats it opens share, so the system zooms a card into its chat and back.
    @Entry var chatZoomNamespace: Namespace.ID?
}

private struct ChatZoomDestination: ViewModifier {
    @Environment(\.chatZoomNamespace) private var namespace
    let id: UUID

    func body(content: Content) -> some View {
        if let namespace {
            content.navigationTransition(.zoom(sourceID: id, in: namespace))
        } else {
            content
        }
    }
}

private struct ChatZoomSource: ViewModifier {
    @Environment(\.chatZoomNamespace) private var namespace
    let id: UUID

    func body(content: Content) -> some View {
        if let namespace {
            content.matchedTransitionSource(id: id, in: namespace) { $0.clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous)) }
        } else {
            content
        }
    }
}

extension View {
    func chatZoomDestination(id: UUID) -> some View { modifier(ChatZoomDestination(id: id)) }
    func chatZoomSource(id: UUID) -> some View { modifier(ChatZoomSource(id: id)) }
}
