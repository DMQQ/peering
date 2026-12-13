import PeeringKit
import SwiftUI

#if DEBUG
#Preview("User message") {
    AgentTranscriptRow(item: AgentChatPreviewData.item(AgentChatPreviewData.userText), expandedTools: .constant([]), canSend: true, resend: { _ in })
        .agentPreviewCanvas()
}

#Preview("User message naming a file") {
    AgentTranscriptRow(item: AgentChatPreviewData.item(AgentChatPreviewData.userWithFile), expandedTools: .constant([]), canSend: true, resend: { _ in })
        .agentPreviewCanvas()
}

#Preview("Reply, finished") {
    AgentTranscriptRow(item: AgentChatPreviewData.item(AgentChatPreviewData.replyMarkdown), expandedTools: .constant([]), canSend: true, resend: { _ in })
        .agentPreviewCanvas()
}

#Preview("Reply, still arriving") {
    AgentTranscriptRow(
        item: AgentChatPreviewData.item(AgentChatPreviewData.replyStreaming),
        expandedTools: .constant([]),
        canSend: true,
        resend: { _ in },
        streams: true
    )
    .agentPreviewCanvas()
}

#Preview("Thinking, collapsed") {
    AgentTranscriptRow(item: AgentChatPreviewData.item(AgentChatPreviewData.thinking), expandedTools: .constant([]), canSend: true, resend: { _ in })
        .agentPreviewCanvas()
}

#Preview("Thinking, expanded") {
    let row = AgentChatPreviewData.item(AgentChatPreviewData.thinking)
    AgentTranscriptRow(item: row, expandedTools: .constant([row.id]), canSend: true, resend: { _ in })
        .agentPreviewCanvas()
}

#Preview("Tool, edit collapsed") {
    AgentTranscriptRow(item: AgentChatPreviewData.item(AgentChatPreviewData.toolEdit), expandedTools: .constant([]), canSend: true, resend: { _ in })
        .agentPreviewCanvas()
}

#Preview("Tool, edit expanded to its diff") {
    let row = AgentChatPreviewData.item(AgentChatPreviewData.toolEdit)
    AgentTranscriptRow(item: row, expandedTools: .constant([row.id]), canSend: true, resend: { _ in })
        .agentPreviewCanvas()
}

#Preview("Tool, command running") {
    AgentTranscriptRow(item: AgentChatPreviewData.item(AgentChatPreviewData.toolRunning), expandedTools: .constant([]), canSend: true, resend: { _ in })
        .agentPreviewCanvas()
}

#Preview("Tool, command finished with output") {
    let row = AgentChatPreviewData.item(AgentChatPreviewData.toolDoneWithOutput)
    AgentTranscriptRow(item: row, expandedTools: .constant([row.id]), canSend: true, resend: { _ in })
        .agentPreviewCanvas()
}

#Preview("Tool, command failed") {
    let row = AgentChatPreviewData.item(AgentChatPreviewData.toolFailed)
    AgentTranscriptRow(item: row, expandedTools: .constant([row.id]), canSend: true, resend: { _ in })
        .agentPreviewCanvas()
}

#Preview("Tool, waiting on approval") {
    AgentTranscriptRow(
        item: AgentChatPreviewData.item(AgentChatPreviewData.toolAwaitingApproval),
        expandedTools: .constant([]),
        canSend: true,
        resend: { _ in },
        approval: AgentChatPreviewData.pendingApproval(AgentChatPreviewData.testCall, reason: AgentChatPreviewData.bashAskReason)
    )
    .agentPreviewCanvas()
}

#Preview("Tool, denied") {
    AgentTranscriptRow(item: AgentChatPreviewData.item(AgentChatPreviewData.toolDenied), expandedTools: .constant([]), canSend: true, resend: { _ in })
        .agentPreviewCanvas()
}

#Preview("Tool, plan update") {
    AgentTranscriptRow(item: AgentChatPreviewData.item(AgentChatPreviewData.toolPlan), expandedTools: .constant([]), canSend: true, resend: { _ in })
        .agentPreviewCanvas()
}

#Preview("Sub-agent, still working") {
    AgentTranscriptRow(
        item: AgentChatPreviewData.item(AgentChatPreviewData.subagent),
        expandedTools: .constant([]),
        canSend: true,
        resend: { _ in },
        openSubagent: {},
        subagentSteps: 2
    )
    .agentPreviewCanvas()
}

#Preview("Notice") {
    AgentTranscriptRow(item: AgentChatPreviewData.item(AgentChatPreviewData.notice), expandedTools: .constant([]), canSend: true, resend: { _ in })
        .agentPreviewCanvas()
}

#Preview("Failure") {
    AgentTranscriptRow(item: AgentChatPreviewData.item(AgentChatPreviewData.failure), expandedTools: .constant([]), canSend: true, resend: { _ in })
        .agentPreviewCanvas()
}

#Preview("Turn summary, finished") {
    AgentTranscriptRow(item: AgentChatPreviewData.item(AgentChatPreviewData.summaryDone), expandedTools: .constant([]), canSend: true, resend: { _ in })
        .agentPreviewCanvas()
}

#Preview("Turn summary, stopped") {
    AgentTranscriptRow(item: AgentChatPreviewData.item(AgentChatPreviewData.summaryStopped), expandedTools: .constant([]), canSend: true, resend: { _ in })
        .agentPreviewCanvas()
}

#Preview("Turn summary, failed") {
    AgentTranscriptRow(item: AgentChatPreviewData.item(AgentChatPreviewData.summaryFailed), expandedTools: .constant([]), canSend: true, resend: { _ in })
        .agentPreviewCanvas()
}
#endif
