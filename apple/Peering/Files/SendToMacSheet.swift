import RemoteCore
import SwiftUI

/// The Mac's folders in a sheet with the shared files waiting at the bottom: pick where they go, tap Send.
struct SendToMacSheet: View {
    @Environment(SessionModel.self) private var model
    let files: [URL]
    let finished: () -> Void

    @State private var started = false

    private var browser: UUID? { model.browserID }

    /// Not ``SessionModel/folderProgress(sessionID:)``: a run that has stopped keeps its line up in front of the folder it filled, and read as sending it left this sheet on a disabled button for good.
    private var isSending: Bool {
        guard let browser else { return false }
        return model.isUploading(sessionID: browser)
    }

    private var hasFailed: Bool {
        guard let browser else { return false }
        return model.uploadFailure(sessionID: browser) != nil
    }

    var body: some View {
        MacFilePicker(destinationAction: action)
            .onChange(of: isSending) { was, now in
                // A send that failed stays up, so its reason in the list is read before the sheet and the staged files go.
                if started, was, !now, !hasFailed { finished() }
            }
    }

    private var action: DestinationAction {
        if started, !isSending {
            return DestinationAction(title: String(localized: "Done"), isAvailable: true, perform: finished)
        }
        return DestinationAction(
            title: isSending ? String(localized: "Sending…") : String(localized: "Send \(files.count) here"),
            isAvailable: !isSending && model.browserPath != nil,
            perform: send
        )
    }

    private func send() {
        guard let browser, let folder = model.browserPath else { return }
        model.uploadItems(files, toFolder: folder, sessionID: browser)
        // Only a send that began: one refused at the door left this sheet offering Done over files that never left.
        started = isSending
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
