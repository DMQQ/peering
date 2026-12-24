import SSHCore
import SwiftUI

/// What ``TerminalControls`` needs of a shell, on a Mac or a server.
struct TerminalShell {
    var isEnabled: Bool
    var isBrowsing: Bool
    /// Raw bytes to the shell.
    var send: (String) -> Void
    /// A line that was just finished by Return, for history and the tab's name.
    var submitted: (String) -> Void = { _ in }
    var run: (SSHQuickCommand) -> Void
    var toggleFiles: () -> Void
    var end: () -> Void
    var newShell: (() -> Void)?
    var ports: AnyView?
    var portsSymbol = "point.3.connected.trianglepath.dotted"
}
