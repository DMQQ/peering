import SSHCore
import SwiftUI

extension SSHTerminalScreen {
    /// The full connecting screen only for a first shell: with others open the tabs must stay.
    var showsStage: Bool {
        terminal.phase == .connecting && model.openShells.count == 1
    }

    var shell: TerminalShell {
        TerminalShell(
            isEnabled: canType,
            isBrowsing: isBrowsing,
            send: { model.send(Data($0.utf8), to: terminal) },
            run: { model.run($0, on: terminal) },
            toggleFiles: { toggleBrowsing() },
            end: { model.requestClose(terminal) },
            newShell: { model.openAnotherShell(on: terminal) },
            ports: AnyView(SSHPortsPanel(hostID: terminal.host.id, fallback: terminal.host, model: model)),
            portsSymbol: portsSymbol
        )
    }

    private var portsSymbol: String {
        if model.hasBrokenForward(on: terminal.host) { return "exclamationmark.triangle" }
        return model.hasRunningForward(on: terminal.host)
            ? "point.3.filled.connected.trianglepath.dotted" : "point.3.connected.trianglepath.dotted"
    }

    func showPendingPanel() {
        guard terminal.phase == .live, let panel = model.pendingPanel else { return }
        model.pendingPanel = nil
        isTyping = false
        switch panel {
        case .files: if !isBrowsing { toggleBrowsing() }
        case .ports: openPanel = .ports
        }
    }
}

extension View {
    func endShellPrompt(model: SSHModel) -> some View {
        terminalEndPrompt(
            name: model.pendingClose?.title ?? "",
            detail: String(localized: "The shell on the server stops, along with anything running in it. Your other shells are left alone."),
            isPresented: Binding(
                get: { model.pendingClose != nil },
                set: { if !$0 { model.pendingClose = nil } }
            ),
            onEnd: {
                guard let terminal = model.pendingClose else { return }
                model.close(terminal)
                model.pendingClose = nil
            }
        )
    }
}
