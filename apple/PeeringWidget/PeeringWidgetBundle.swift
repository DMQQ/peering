import SwiftUI
import WidgetKit

@main
struct PeeringWidgetBundle: WidgetBundle {
    var body: some Widget {
        MacsWidget()
        AgentsWidget()
        ApprovalsWidget()
        RoutinesWidget()
        MacStatusWidget()
        SessionLiveActivity()
        TerminalLiveActivity()
        AgentChatLiveActivity()
    }
}
