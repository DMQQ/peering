import PeeringKit
import RemoteCore
import SwiftUI

/// The card's screen: every folder with files waiting, each with its first few files, as mono lines on the dark pane a terminal's output sits on.
struct AgentToReviewPreview: View {
    let folders: [AgentReviewFolder]
    var note: String?

    private static let filesPerFolder = 4

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(folders) { folder in
                section(folder)
            }
            if let note {
                Text(verbatim: note)
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.35))
            }
        }
        .frame(maxWidth: .infinity, minHeight: 74, alignment: .topLeading)
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(.black.opacity(0.35))
    }

    private func section(_ folder: AgentReviewFolder) -> some View {
        let more = folder.files.count - Self.filesPerFolder
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Image(systemName: "folder")
                    .font(.system(size: 10, weight: .semibold))
                Text(verbatim: (folder.directory as NSString).lastPathComponent)
                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 8)
                // With one folder the title bar's totals are already this folder's.
                if folders.count > 1 {
                    let stats = folder.stats
                    DiffCounts(added: stats.added, removed: stats.removed, font: .system(size: 10.5, weight: .semibold, design: .monospaced))
                }
            }
            .foregroundStyle(.white.opacity(0.85))
            ForEach(folder.files.prefix(Self.filesPerFolder), id: \.path) { file in
                HStack(spacing: 8) {
                    Text(verbatim: (file.path as NSString).lastPathComponent)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.5))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 8)
                    DiffCounts(added: file.added, removed: file.removed, font: .system(size: 10.5, weight: .semibold, design: .monospaced))
                }
            }
            if more > 0 {
                Text("+\(more) more")
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.35))
            }
        }
    }
}

/// The card's outline with its text still to come: the same height as the header, so the real card replaces it without moving the page.
struct AgentToReviewPlaceholder: View {
    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(.white.opacity(0.08))
                .frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 6) {
                Capsule().fill(.white.opacity(0.1)).frame(width: 84, height: 10)
                Capsule().fill(.white.opacity(0.06)).frame(width: 130, height: 8)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(LinearGradient(colors: [.white.opacity(0.1), .white.opacity(0.03)], startPoint: .top, endPoint: .bottom))
        }
        .accessibilityHidden(true)
    }
}

#if DEBUG
#Preview("Two folders, one with more") {
    AgentToReviewPreview(folders: [
        AgentReviewFolder(directory: "/Users/me/shop", files: AgentHubPreviewData.changedFiles + [
            AgentChangedFile(path: "Sources/Orders/Checkout.swift", kind: .modified, added: 6, removed: 2, diff: nil),
        ]),
        AgentReviewFolder(directory: "/Users/me/site", files: Array(AgentHubPreviewData.changedFiles.suffix(1))),
    ])
    .darkPreviewCanvas()
}

#Preview("Placeholder") {
    AgentToReviewPlaceholder()
        .darkPreviewCanvas()
}
#endif
