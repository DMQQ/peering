import RemoteCore
import SwiftUI

/// The Mac's folders in a sheet with the shared files waiting at the bottom: pick where they go, tap Send.
struct SendToMacSheet: View {
    @Environment(SessionModel.self) private var model
    let files: [URL]
    let finished: () -> Void

    @State private var started = false

    private var browser: UUID? { model.browserID }

    private var isSending: Bool {
        guard let browser else { return false }
        return model.isUploading(sessionID: browser) || model.folderProgress(sessionID: browser) != nil
    }

    var body: some View {
        MacFilePicker()
            .safeAreaInset(edge: .bottom, spacing: 0) { bar }
            .onChange(of: isSending) { was, now in
                if started, was, !now { finished() }
            }
    }

    private var bar: some View {
        Group {
            if started, !isSending {
                Button(action: finished) { Text("Done").frame(maxWidth: .infinity) }
            } else {
                Button(action: send) {
                    Text(isSending ? String(localized: "Sending…") : String(localized: "Send \(files.count) here"))
                        .frame(maxWidth: .infinity)
                }
                .disabled(isSending || model.browserPath == nil)
            }
        }
        .buttonStyle(.sheetPrimary)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .reviewBottomBackdrop()
    }

    private func send() {
        guard let browser, let folder = model.browserPath else { return }
        started = true
        model.uploadItems(files, toFolder: folder, sessionID: browser)
    }
}

extension View {
    /// Shows the send sheet once files are waiting and a Mac is connected, since the folders it lists come from that Mac.
    func sendsSharedFilesToMac() -> some View { modifier(SendsSharedFilesToMac()) }
}

private struct SendsSharedFilesToMac: ViewModifier {
    @Environment(SessionModel.self) private var model
    private let uploads = SharedUploads.shared

    private var isPresented: Binding<Bool> {
        Binding(
            get: { !uploads.files.isEmpty && model.phase == .ready },
            set: { if !$0 { dismiss() } }
        )
    }

    func body(content: Content) -> some View {
        content.sheet(isPresented: isPresented) {
            SendToMacSheet(files: uploads.files, finished: dismiss)
                .presentationDragIndicator(.visible)
                .formSheetBackground()
        }
    }

    private func dismiss() {
        SharedInbox.discard(uploads.files)
        uploads.files = []
    }
}
