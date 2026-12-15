import SSHCore
import SwiftUI

extension View {
    /// Asked first because a delete takes the saved password or key and the passcode with it, and none of that comes back.
    func deleteServerPrompt(
        host: SSHHost?,
        isPresented: Binding<Bool>,
        onDelete: @escaping () -> Void
    ) -> some View {
        alert("Delete \(host?.displayName ?? String(localized: "this server"))?", isPresented: isPresented) {
            Button("Keep it", role: .cancel) { }
            Button("Delete", role: .destructive, action: onDelete)
        } message: {
            Text("Its saved password or key and its passcode are deleted from this iPhone too. Nothing on the server itself is touched.")
        }
    }
}
