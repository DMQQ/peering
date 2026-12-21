import UIKit

/// One line for the person's own AI assistant, which reads the setup file it names. The steps live there, on the site, so they are fixed in one place and this never goes stale.
enum AISetup {
    static let guideURL = "https://getpeering.app/ai-setup.txt"

    static let prompt = "Set up Peering on my Mac and iPhone. Read \(guideURL) and follow it with me, step by step. Ask before you download or change anything, and tell me when I need to click something myself."

    static func copyPrompt() {
        UIPasteboard.general.string = prompt
    }
}
