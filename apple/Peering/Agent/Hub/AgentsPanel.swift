import PeeringKit
import SwiftUI

#if DEBUG
extension AgentHistory {
    /// A screenshot run asks for a history to show. Only a phone that has never kept one is given it.
    static func seedIfRequested() {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: "Peering.seedAgentHistory"),
              defaults.data(forKey: key) == nil else { return }
        let day: TimeInterval = 86_400
        let hour: TimeInterval = 3_600
        let mac = "Damian's MacBook Pro"
        let seed: [(String, TimeInterval)] = [
            ("claude", 2 * hour), ("codex", day), ("opencode", 3 * day),
            ("claude", 4 * day), ("hermes", 7 * day), ("codex", 9 * day),
        ]
        for (agentID, age) in seed.reversed() {
            record(agentID: agentID, macName: mac, at: .now - age)
        }
    }
}
#endif

extension SessionModel {
    func launchAgent(_ agent: TerminalAgent, restarting entry: AgentLaunch? = nil) {
        let macName = hostName ?? String(localized: "the Mac")
        if let entry {
            AgentHistory.restart(entry, macName: macName)
        } else {
            AgentHistory.record(agentID: agent.id, macName: macName)
        }
        // Same step as typing the command: these programs lay out for 80 columns, and only the smallest text size fits that on an upright phone.
        if TerminalProgram.prefersSmallText(agent.command) {
            UserDefaults.standard.set(TerminalMetrics.TextSize.tiny.rawValue, forKey: PreferenceKeys.terminalTextSize)
        }
        runInNewTerminal(agent.command)
    }
}
