import Foundation
import PeeringKit
import os

extension TerminalSessionManager {
    private static let agentNames = ["claude", "codex", "opencode", "hermes", CursorAdapter.command, "aider"]
    private static let agentProbe = CachedProbe<[String]>(lifetime: 60)

    /// Each probe starts an interactive login shell, so callers share one in flight and its answer for a minute.
    static func probeAgents(_ reply: @escaping @Sendable ([String]) -> Void) {
        switch agentProbe.request(at: ProcessInfo.processInfo.systemUptime, reply: reply) {
        case .answer(let names):
            reply(names)
        case .wait:
            return
        case .start:
            DispatchQueue.global(qos: .utility).async {
                let found = installedAgents()
                agentProbe.finish(found, at: ProcessInfo.processInfo.systemUptime)
            }
        }
    }

    /// Where agents usually install themselves when the shell cannot be asked. It once named them all then, and the phone offered agents the Mac did not have.
    private static func installedAgents() -> [String] {
        guard let answer = LoginShell.output(of: LoginShellCommand.script(naming: agentNames)) else {
            terminalLog.error("the login shell did not say which agents it has")
            return agentNames.filter { AgentEnvironment.commonInstall(of: $0) != nil }
        }
        return LoginShellCommand.names(agentNames, in: answer)
    }
}
