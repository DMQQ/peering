import PeeringKit
import RemoteCore
import SwiftUI

struct AgentTranscriptRow: View {
    let item: AgentTranscriptItem
    let expansion: ExpansionMemory
    /// This row's own flag, so opening it redraws it and nothing else; nil until first touched, when the memory answers.
    @State private var openOverride: Bool?
    let canSend: Bool
    let resend: (String) -> Void
    /// Nil where the transcript cannot be answered from: the peek and the sub-agent sheet.
    var cite: ((String) -> Void)?
    /// Set while this tool call is the question the agent is waiting on.
    var approval: AgentApproval?
    var review: (AgentApproval) -> Void = { _ in }
    /// Set for a `Task` call whose sub-agent has done something to show: the card opens it instead of expanding.
    var openSubagent: (() -> Void)?
    var subagentSteps: Int?
    /// True for the reply that has just arrived: it is shown being typed instead of appearing whole.
    var streams = false
    @ScaledMetric(relativeTo: .body) private var replySize = AgentPlainText.bodySize

    var body: some View {
        switch item {
        case .user(let id, let text):
            let (files, rest) = AgentMentions.split(text)
            let (quote, said) = AgentCitation.split(files.isEmpty ? text : rest)
            HStack {
                Spacer(minLength: 40)
                VStack(alignment: .trailing, spacing: 6) {
                    ForEach(files, id: \.self) { path in
                        AgentFileChip(name: (path as NSString).lastPathComponent, symbol: AgentFileGlyph.symbol(for: path))
                    }
                    if let quote { AgentQuoteCard(text: quote) }
                    if !said.isEmpty || (files.isEmpty && quote == nil) {
                        AgentPlainText(text: said)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            // The one blue, by request: a faint white bubble was barely visible on the backdrop.
                            .background(ColorPalette.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }
                .contextMenu {
                    Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = text }
                        .menuInk()
                    if let cite {
                        Button("Cite", systemImage: "quote.opening") { cite(text) }
                            .menuInk()
                    }
                    if canSend {
                        Button("Ask again", systemImage: "arrow.clockwise") { resend(text) }
                            .menuInk()
                    }
                }
            }
            .id(id)

        case .reply(let id, let text):
            Group {
                if streams {
                    // Inline markdown only while words arrive; the finished reply gets blocks, tables and code.
                    StreamingReply(text: .constant(text), phase: .streaming, tint: .white, style: replyStyle)
                } else {
                    AgentMarkdownText(text: text)
                }
            }
            .contextMenu {
                Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = text }
                    .menuInk()
                if let cite {
                    Button("Cite", systemImage: "quote.opening") { cite(text) }
                        .menuInk()
                }
            }
            .id(id)

        case .tool(let id, let tool):
            AgentToolCard(tool: tool, isExpanded: isExpanded, subagentSteps: subagentSteps) {
                if let approval {
                    review(approval)
                    return
                }
                if let openSubagent {
                    openSubagent()
                    return
                }
                toggleExpanded(id)
            }
            .contextMenu {
                if let output = tool.output, !output.isEmpty {
                    Button("Copy output", systemImage: "doc.on.doc") { UIPasteboard.general.string = output }
                        .menuInk()
                }
                if let detail = tool.call.detail, !detail.isEmpty {
                    Button("Copy \(tool.call.title)", systemImage: "terminal") { UIPasteboard.general.string = detail }
                        .menuInk()
                }
                Button(
                    isExpanded ? "Hide details" : "Show details",
                    systemImage: isExpanded ? "chevron.up" : "chevron.down"
                ) {
                    toggleExpanded(id)
                }
                .menuInk()
            }
            .id(id)

        case .thinking(let id, let text):
            AgentReasoningRow(text: text, isExpanded: isExpanded) {
                toggleExpanded(id)
            }
            .contextMenu {
                Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = text }
                    .menuInk()
            }
            .id(id)

        case .notice(_, let text):
            HStack(spacing: 6) {
                Image(systemName: "info.circle")
                    .font(.caption)
                Text(HostWireText.localized(text))
                    .font(.footnote)
            }
            .foregroundStyle(.white.opacity(0.5))

        case .failure(_, let text):
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.caption)
                Text(HostWireText.localized(text))
                    .font(.footnote)
            }
            .foregroundStyle(ColorPalette.danger)

        case .summary(_, let summary):
            AgentTurnSummaryPill(summary: summary)
        }
    }

    private var isExpanded: Bool { openOverride ?? expansion.contains(item.id) }

    private func toggleExpanded(_ id: UUID) {
        let opening = !isExpanded
        expansion.set(id, open: opening)
        withAnimation(Motion.settle) { openOverride = opening }
    }

    /// The finished reply's type (AgentMarkdownText), so the words do not change face when the stream ends.
    private var replyStyle: StreamingReply.Style {
        var style = Self.replyColours
        style.bodyFont = .system(size: replySize)
        return style
    }

    /// The house palette is signal red; the chat is white on the backdrop, and the header repeats what the row says.
    private static let replyColours: StreamingReply.Style = {
        var style = StreamingReply.Style.standard
        style.showsHeader = false
        style.text = .white.opacity(0.95)
        style.bodyWeight = .regular
        style.muted = .white.opacity(0.5)
        style.cursor = .white
        style.signal = .white
        style.dots = [.white, .white.opacity(0.7), .white.opacity(0.45)]
        style.mark = .white
        style.actionInk = .white
        style.success = .white
        return style
    }()
}
