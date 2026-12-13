import PeeringKit
import RemoteCore
import SwiftUI

/// What a long press on a Mac file shows above its menu: the picture, the PDF or the first lines of text, read through the same preview the file's page uses, so opening it straight after shows it at once. Anything else is a card with what the row already knows.
struct MacFilePeek: View {
    let entry: RemoteDirectoryEntry
    let path: String
    let sessionID: UUID

    @Environment(SessionModel.self) private var model
    @State private var retainedSession: MacSession?

    private static let size = CGSize(width: 340, height: 420)
    /// Enough text to fill the peek; drawing the whole of a large file only slows the press.
    private static let textCharacters = 4_000

    private var showsContents: Bool {
        FilePeek.of(name: entry.name, isDirectory: entry.isDirectory) == .contents
    }

    private var loaded: RemoteFilePreview? {
        guard let preview = model.filePreview, preview.terminalID == sessionID, preview.path == path, preview.isComplete else { return nil }
        return preview
    }

    var body: some View {
        Group {
            if !showsContents {
                card
            } else if model.browseFailure(path, sessionID: sessionID) != nil {
                card
            } else if let loaded {
                contents(of: loaded)
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .background(ColorPalette.backdrop)
        .accessibilityIdentifier("macFilePeek")
        .task(id: path) {
            guard showsContents, loaded == nil else { return }
            retainedSession = model.retainPreview()
            model.openFileScope()
            model.previewFile(path, sessionID: sessionID)
        }
        .onDisappear {
            retainedSession?.releasePreview()
            retainedSession = nil
        }
    }

    @ViewBuilder
    private func contents(of preview: RemoteFilePreview) -> some View {
        if preview.kind == .pdf, !preview.isTruncated {
            RemotePDFView(data: preview.data, identity: preview.path)
        } else if preview.kind.isDrawn, preview.kind != .video, !preview.isTruncated {
            RemoteImageView(data: preview.data, kind: preview.kind, identity: preview.path)
        } else if preview.kind == .text, !preview.data.isEmpty {
            ScrollView {
                Text(verbatim: String(preview.text.prefix(Self.textCharacters)))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(ColorPalette.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
            }
            .scrollDisabled(true)
        } else {
            card
        }
    }

    private var card: some View {
        VStack(spacing: 12) {
            Image(systemName: entry.kind.symbol)
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(entry.kind.tint)
            Text(entry.name)
                .font(.headline)
                .foregroundStyle(ColorPalette.ink)
                .multilineTextAlignment(.center)
                .lineLimit(3)
            Text(FileEntrySummary.plain(isDirectory: entry.isDirectory, isSymlink: entry.isSymlink, size: entry.size, modified: entry.modified))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
