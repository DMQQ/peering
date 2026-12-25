import PeeringKit
import RemoteCore
import SwiftUI

extension AgentChatScreen {
    func offersModelPicker(_ session: RemoteAgentSession) -> Bool {
        AgentModelName.offersPicker(agentID: session.agentID)
    }

    func shortModel(_ session: RemoteAgentSession) -> String {
        session.model.map(AgentModelName.short) ?? String(localized: "Default")
    }

    /// The one row over the composer, there only when the agent's last turn suggests what to do next: a new or busy chat keeps the screen. Model and permissions are behind the header's menu.
    @ViewBuilder
    func chipRow(_ session: RemoteAgentSession, followUps: [AgentFollowUps.Suggestion], watch: (() -> Void)?) -> some View {
        if !followUps.isEmpty || watch != nil {
            HStack(spacing: 8) {
                ScrollView(.horizontal, showsIndicators: false) {
                    AgentFollowUpBar(suggestions: followUps, choose: { follow(up: $0, in: session) }, watchOnMac: watch, embedded: true)
                }
                if let usage = session.usage, AgentContextBar.hasContent(usage) {
                    AgentContextBar(usage: usage) { showsUsage = true }
                }
            }
            // Clear of the tray's corner curves, which the chips' own rounder ends would otherwise crowd.
            .padding(.horizontal, Self.trayInset)
            .padding(.bottom, 6)
        }
    }

    /// The folder under the agent's name, led by how freely the agent may act: the one setting worth seeing without opening anything.
    func headerDetail(_ session: RemoteAgentSession) -> String {
        guard session.permissionModes.count > 1 else { return session.directory }
        return "\(AgentPermissionModeMenu.title(permissionMode(of: session))) · \(session.directory)"
    }

    private func permissionMode(of session: RemoteAgentSession) -> AgentPermissionMode {
        session.permissionMode ?? session.permissionModes.first ?? .manual
    }

    @ViewBuilder
    private func optionMenus(_ session: RemoteAgentSession) -> some View {
        if offersModelPicker(session) {
            Menu {
                Button("Default") { model.setAgentModel(nil, in: session.id) }
                ForEach(AgentModelName.suggestions(agentID: session.agentID, hostChoices: session.modelChoices), id: \.self) { name in
                    Button {
                        model.setAgentModel(name, in: session.id)
                    } label: {
                        if AgentModelName.isCurrent(name, current: session.model) {
                            Label(AgentModelName.short(name), systemImage: "checkmark")
                        } else {
                            Text(AgentModelName.short(name))
                        }
                    }
                }
                Divider()
                Button("Custom…") {
                    modelText = session.model ?? ""
                    typingModelFor = session.id
                }
            } label: {
                Label(shortModel(session), systemImage: "cpu")
            }
            .accessibilityIdentifier("chat.modelMenu")
        }
        if session.permissionModes.count > 1 {
            let current = permissionMode(of: session)
            Menu {
                ForEach(session.permissionModes, id: \.self) { mode in
                    Button {
                        model.setAgentPermissionMode(mode, in: session.id)
                    } label: {
                        Text(AgentPermissionModeMenu.title(mode))
                        Text(AgentPermissionModeMenu.detail(mode, agentID: session.agentID))
                        Image(systemName: mode == current ? "checkmark" : AgentPermissionModeMenu.symbol(mode))
                    }
                }
            } label: {
                Label(AgentPermissionModeMenu.title(current), systemImage: AgentPermissionModeMenu.symbol(current))
            }
        }
    }

    /// In the navigation bar's trailing corner, where a screen's own actions live.
    func moreMenu(_ session: RemoteAgentSession) -> some View {
        Menu {
            optionMenus(session)
            Divider()
            Button { showsUsage = true } label: {
                Label("Usage and limits", systemImage: "gauge.with.dots.needle.33percent")
            }
            Button { showsSpendingCap = true } label: {
                Label("Spending cap", systemImage: "gauge.with.dots.needle.100percent")
            }
            Button { showsChanges = true } label: {
                Label("Changes", systemImage: "doc.badge.gearshape")
            }
            Button { showsPreview = true } label: {
                Label("Web preview", systemImage: "safari")
            }
            Button("Rename", systemImage: "character.cursor.ibeam") { beginRename(session) }
            Divider()
            Button(role: .destructive) { pendingClose = session } label: {
                Label("End chat", systemImage: "xmark")
            }
        } label: {
            Image(systemName: "ellipsis")
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text("Chat options"))
    }
}

enum ChatChips {
    static let height: CGFloat = 30
}
