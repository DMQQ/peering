#if DEBUG
import SwiftUI

#Preview("Command, allow or deny") {
    if let approval = AgentChatPreviewData.pendingApproval(AgentChatPreviewData.testCall, reason: AgentChatPreviewData.bashAskReason) {
        AgentApprovalSheet(approval: approval, answer: { _ in })
    }
}

#Preview("Command, no reason given") {
    if let approval = AgentChatPreviewData.pendingApproval(AgentChatPreviewData.testCall, reason: nil) {
        AgentApprovalSheet(approval: approval, answer: { _ in })
    }
}

#Preview("Edit, allow or deny") {
    if let approval = AgentChatPreviewData.pendingApproval(AgentChatPreviewData.editCall, reason: nil) {
        AgentApprovalSheet(approval: approval, answer: { _ in })
    }
}

#Preview("Question, first of three") {
    if let approval = AgentChatPreviewData.pendingApproval(AgentChatPreviewData.questionCall, reason: nil) {
        AgentApprovalSheet(approval: approval, answer: { _ in })
    }
}

#Preview("Plan, to approve") {
    if let approval = AgentChatPreviewData.pendingApproval(AgentChatPreviewData.planApprovalCall, reason: nil) {
        AgentApprovalSheet(approval: approval, answer: { _ in }, approvePlan: { _ in })
    }
}
#endif
