import SwiftUI
import UIKit

/// A picture of each chat as it last looked on screen, so a card in the switcher is the chat itself shrunk down and a tapped card grows into something that looks like where it lands.
@MainActor
final class ChatSnapshots {
    static let shared = ChatSnapshots()

    private var images: [UUID: UIImage] = [:]

    func image(for chat: UUID) -> UIImage? { images[chat] }

    /// Taken from the live window just before the switcher covers it. Pictures of chats that are no longer open are dropped here, so they do not pile up.
    func capture(_ chat: UUID, keeping open: Set<UUID>) {
        images = images.filter { open.contains($0.key) }
        guard let window = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive })?
            .keyWindow
        else { return }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let renderer = UIGraphicsImageRenderer(bounds: window.bounds, format: format)
        images[chat] = renderer.image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: false)
        }
    }
}
