import PeeringKit
import RemoteCore
import SwiftUI

struct AgentPlainText: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 15.5))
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
