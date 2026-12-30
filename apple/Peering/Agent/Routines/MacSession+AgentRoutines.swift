import Foundation
import PeeringKit
import RemoteCore

extension MacSession {
    /// Awaited only once the request has left: nothing answers one that did not, and the mark would file the next unrelated refusal as a routine's.
    func sendRoutineRequest(_ request: AgentRequest) {
        agentRoutineFailure = nil
        if wire?.sendAgent(request) == true { agentRoutinesAwaiting = true }
    }
}

extension SessionModel {
    var agentRoutines: [AgentRoutine]? { activeSession?.agentRoutines }

    var agentRoutineFailure: String? { activeSession?.agentRoutineFailure }

    /// The chat agents this Mac offers, in the order the hub shows them.
    var routineAgents: [TerminalAgent] {
        TerminalAgent.offered.filter { $0.supportsChat && activeSession?.hostChatAgents.contains($0.id) == true }
    }

    /// The modes a chat with this agent listed, or every mode when none is open to ask; the Mac refuses one its CLI lacks.
    func routineModes(for agentID: String) -> [AgentPermissionMode] {
        let known = activeSession?.agentSessions.first { $0.agentID == agentID && !$0.permissionModes.isEmpty }?.permissionModes
        return known ?? AgentPermissionMode.allCases
    }

    func refreshAgentRoutines() { activeSession?.sendRoutineRequest(.listRoutines) }

    func saveAgentRoutine(_ routine: AgentRoutine) { activeSession?.sendRoutineRequest(.saveRoutine(routine)) }

    func deleteAgentRoutine(_ id: UUID) { activeSession?.sendRoutineRequest(.deleteRoutine(id: id)) }

    func runAgentRoutineNow(_ id: UUID) { activeSession?.sendRoutineRequest(.runRoutineNow(id: id)) }
}
