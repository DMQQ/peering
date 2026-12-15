import PeeringKit
import RemoteCore
import SwiftUI

/// A file opened from the Mac's folders, as a page of its own so the system back button is the way out. Leaving it drops the preview the model holds.
struct MacFilePreviewScreen: View {
    let path: String
    /// Adds a Download button: the Get file sheet previews first and saves on request.
    var offersDownload = false

    @Environment(SessionModel.self) private var model
    @State private var retainedSession: MacSession?

    private func modified(_ id: UUID) -> Date? {
        let folder = (path as NSString).deletingLastPathComponent
        let name = (path as NSString).lastPathComponent
        return model.directory(folder.isEmpty ? "/" : folder, sessionID: id)?.entries.first { $0.name == name }?.modified
    }

    var body: some View {
        Group {
            if let id = model.browserID, let preview = model.filePreview, preview.terminalID == id, preview.path == path {
                FilePreviewPanel(
                    preview: preview,
                    failure: model.browseFailure(preview.path, sessionID: id),
                    isSaving: model.isWritingFile(sessionID: id),
                    saveFailure: model.saveFailure(sessionID: id),
                    onRevealPath: nil,
                    usesToolbars: true,
                    modified: modified(id),
                    onSave: { model.saveFile($0, sessionID: id) }
                )
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .pageBackdrop()
        .modifier(DownloadOffer(enabled: offersDownload, path: path))
        .navigationTitle((path as NSString).lastPathComponent)
        .navigationBarTitleDisplayMode(.inline)
        // Hidden, so the text scrolls behind the bar and the system's glass edge softens it, as at the bottom.
        .toolbarBackground(.hidden, for: .navigationBar)
        // The scope first, as the folder page does: the Mac keeps one only for the connection that made it, so after a reconnect a read sent without it is never answered.
        // A read that has not finished after a few seconds is asked for again, up to twice, since a lost request looks exactly like a slow one.
        // Keyed on readiness too: a read sent over a connection that then dropped is never answered, so coming back from the background asks again.
        .task(id: PreviewRequest(path: path, isReady: model.phase == .ready, session: model.browserID)) {
            guard model.phase == .ready, let id = model.browserID else { return }
            if let shown = model.filePreview, shown.terminalID == id, shown.path == path, shown.isComplete { return }
            for _ in 0..<3 {
                model.openFileScope()
                model.previewFile(path, sessionID: id)
                try? await Task.sleep(for: .seconds(8))
                if Task.isCancelled { return }
                if let preview = model.filePreview, preview.path == path, preview.isComplete { return }
                if model.browseFailure(path, sessionID: id) != nil { return }
            }
        }
        .onAppear { retainedSession = model.retainPreview() }
        .onDisappear {
            retainedSession?.releasePreview()
            retainedSession = nil
        }
    }
}

private struct PreviewRequest: Equatable {
    let path: String
    let isReady: Bool
    let session: UUID?
}

/// The Download button and the share sheet it ends in, for a preview opened from the Get file sheet.
private struct DownloadOffer: ViewModifier {
    let enabled: Bool
    let path: String
    @Environment(SessionModel.self) private var model

    func body(content: Content) -> some View {
        if enabled, let id = model.browserID {
            content
                .downloadShareSheet(sessionID: id)
                .safeAreaInset(edge: .bottom) {
                    let progress = model.downloadProgress(sessionID: id)
                    Button {
                        model.downloadFile(path, sessionID: id)
                    } label: {
                        HStack(spacing: 8) {
                            if progress == nil { Image(systemName: "arrow.down.to.line") } else { ProgressView().controlSize(.small) }
                            Text(progress ?? String(localized: "Download to this iPhone"))
                        }
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 22)
                        .frame(height: 46)
                        .glassSurface(in: Capsule(), interactive: true, tint: ColorPalette.accent.opacity(progress == nil ? 1 : 0.5))
                        .contentShape(Capsule())
                    }
                    .buttonStyle(RailButtonStyle(scale: 0.96))
                    .disabled(progress != nil)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 10)
                    .padding(.bottom, 8)
                    .reviewBottomBackdrop()
                }
        } else {
            content
        }
    }
}

#if DEBUG
#Preview("Text file on a connected Mac") {
    MacFilePreviewScreen(path: FilesPreviewData.folder + "/README.md")
        .previewEnvironment(.connected(.lan))
}
#endif
