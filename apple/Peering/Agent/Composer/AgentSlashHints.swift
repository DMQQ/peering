import PeeringKit
import RemoteCore
import SwiftUI

extension SlashSuggestion {
    var symbol: String {
        switch kind {
        case .app: return "iphone"
        case .builtin: return "command"
        case .command: return "slash.circle"
        case .skill: return "wand.and.stars"
        }
    }

    var tag: LocalizedStringKey {
        switch kind {
        case .app: return "In Peering"
        case .builtin: return "Built in"
        case .command: return "Command"
        case .skill: return "Skill"
        }
    }

    var detailText: String {
        switch detail {
        case .usage: return String(localized: "Open usage and limits")
        case .model: return String(localized: "Choose the model")
        case .rename: return String(localized: "Rename this chat")
        case .compact: return String(localized: "Summarise the conversation to free up context")
        case .clear: return String(localized: "Start over with an empty context")
        case .thisProject: return String(localized: "This project")
        case .yours: return String(localized: "Yours")
        }
    }
}

struct AgentSlashList: View {
    let items: [SlashSuggestion]
    let pick: (SlashSuggestion) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if items.isEmpty {
                    Text("Nothing matches")
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.5))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                }
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    if index > 0 { Rectangle().fill(.white.opacity(0.06)).frame(height: 1).padding(.leading, 46) }
                    Button { pick(item) } label: { AgentSlashRow(item: item) }
                        .buttonStyle(.plain)
                }
            }
        }
        .frame(maxHeight: 264)
        .dynamicTypeSize(...DynamicTypeSize.largestOverPage)
        .background(ColorPalette.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        // Opaque under its tone: the transcript scrolls beneath the list.
        .background(ColorPalette.backdrop, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(color: .black.opacity(0.4), radius: 14, y: 6)
    }
}

private struct AgentSlashRow: View {
    let item: SlashSuggestion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // At the accessibility sizes the tag goes under the words, which then have the row's width to wrap in.
        let isStacked = dynamicTypeSize.isAccessibilitySize
        HStack(spacing: 11) {
            Image(systemName: item.symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white.opacity(0.8))
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: "/" + item.name)
                    .scaledFont(size: 14, weight: .medium, design: .monospaced, relativeTo: .subheadline)
                    .foregroundStyle(ColorPalette.ink)
                    .lineLimit(1)
                Text(verbatim: item.detailText)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.5))
                    .lineLimit(isStacked ? 3 : 1)
                if isStacked { tag }
            }
            Spacer(minLength: 6)
            if !isStacked { tag }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        // A minimum: at a fixed 48 the description's larger sizes ran over the command above it.
        .frame(minHeight: 48)
        .contentShape(Rectangle())
    }

    private var tag: some View {
        Text(item.tag)
            .scaledFont(size: 10.5, weight: .semibold, relativeTo: .caption2)
            .foregroundStyle(.white.opacity(0.5))
    }
}

#if DEBUG
#Preview("Slash commands") {
    AgentSlashList(
        items: [
            SlashSuggestion(name: "usage", detail: .usage, kind: .app),
            SlashSuggestion(name: "model", detail: .model, kind: .app),
            SlashSuggestion(name: "compact", detail: .compact, kind: .builtin),
            SlashSuggestion(name: "review-pr", detail: .thisProject, kind: .skill),
        ],
        pick: { _ in }
    )
    .agentPreviewCanvas()
}
#endif
