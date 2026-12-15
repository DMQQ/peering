import SwiftUI

/// A chat whose transcript is not on the phone yet: its folder, what it last said and what it is doing.
struct HubChatDigestFace: View {
    let card: AgentCardDigest

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: (card.directory as NSString).lastPathComponent)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.white.opacity(0.5))
                .lineLimit(1)
            if let preview = card.preview {
                Text(verbatim: preview)
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.8))
                    .lineLimit(8)
            }
            Spacer(minLength: 0)
            if let activity = card.activity {
                Text(verbatim: activity)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(2)
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 14)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(ColorPalette.backdrop)
    }
}

/// A shell's last lines of output, as they stand on its screen.
struct HubTerminalFace: View {
    let terminal: TerminalCardDigest

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            if let folder = terminal.folder {
                Text(verbatim: folder)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.5))
                    .lineLimit(1)
                    .truncationMode(.head)
            }
            Spacer(minLength: 0)
            if terminal.lines.isEmpty {
                Text(terminal.isRunning ? "Nothing on screen" : "Ended")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.35))
            }
            ForEach(Array(terminal.lines.enumerated()), id: \.offset) { offset, line in
                Text(verbatim: line)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.white.opacity(offset == terminal.lines.count - 1 ? 0.9 : 0.55))
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 14)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(ColorPalette.backdrop)
    }
}
