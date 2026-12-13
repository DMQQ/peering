#if DEBUG
import PeeringKit
import RemoteCore
import SwiftUI

#Preview("Window card, running with output") {
    TerminalWindowCard(
        terminal: TerminalCardDigest(TerminalPreviewData.terminal(name: "make", output: TerminalPreviewData.buildOutput)),
        index: 0,
        host: "Build server"
    )
    .padding(16)
    .background(ColorPalette.backdrop)
}

#Preview("Window card, starting with no output") {
    TerminalWindowCard(
        terminal: TerminalCardDigest(TerminalPreviewData.terminal(name: "zsh", output: "")),
        index: 1
    )
    .padding(16)
    .background(ColorPalette.backdrop)
}

#Preview("Window card, waiting for a password") {
    TerminalWindowCard(
        terminal: TerminalCardDigest(TerminalPreviewData.terminal(
            name: "sudo",
            output: "[sudo] password for admin:",
            attention: .password
        )),
        index: 2,
        host: "Staging"
    )
    .padding(16)
    .background(ColorPalette.backdrop)
}

#Preview("Window card, failed with its message") {
    TerminalWindowCard(
        terminal: TerminalCardDigest(TerminalPreviewData.terminal(
            name: "server",
            output: "admin@build:~$ ssh staging\nclient_loop: send disconnect: Broken pipe",
            isRunning: false,
            failure: "Connection lost"
        )),
        index: 3
    )
    .padding(16)
    .background(ColorPalette.backdrop)
}

#Preview("Window card, stopped with a long name") {
    TerminalWindowCard(
        terminal: TerminalCardDigest(TerminalPreviewData.terminal(
            name: "a-very-long-session-name-that-keeps-going-past-the-card",
            output: TerminalPreviewData.serverOutput,
            isRunning: false
        )),
        index: 4,
        host: "build.example.net"
    )
    .padding(16)
    .background(ColorPalette.backdrop)
}
#endif
