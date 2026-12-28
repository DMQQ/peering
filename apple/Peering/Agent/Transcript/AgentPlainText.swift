import PeeringKit
import RemoteCore
import SwiftUI

struct AgentPlainText: View {
    let text: String

    /// The chat's reading size at the default text size. It follows the setting from there, which is what the setting is for.
    static let bodySize: CGFloat = 15.5

    var body: some View {
        Text(text)
            .scaledFont(size: Self.bodySize)
            .foregroundStyle(.white.opacity(0.95))
            .lineSpacing(3)
            .textSelection(.enabled)
    }
}

#if DEBUG
#Preview("Long line, wraps") {
    AgentPlainText(text: "Give orders over $100 a 10% discount, but only on the items that are not already on sale, and keep the old rate for anything placed before today so that nobody is charged more than they were quoted.")
        .agentPreviewCanvas()
}
#endif
