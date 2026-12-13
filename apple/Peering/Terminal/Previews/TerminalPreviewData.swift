#if DEBUG
import Foundation
import PeeringKit
import RemoteCore
import SSHCore

/// Believable shells, commands, servers and forwards for the terminal and SSH previews. Nothing here reaches a network or the Keychain.
enum TerminalPreviewData {
    static func terminal(
        name: String = "zsh",
        output: String = "",
        isRunning: Bool = true,
        attention: TerminalAttentionKind? = nil,
        failure: String? = nil
    ) -> RemoteTerminal {
        var terminal = RemoteTerminal(id: UUID(), name: name, isRunning: isRunning)
        terminal.output = Data(output.replacingOccurrences(of: "\n", with: "\r\n").utf8)
        terminal.attention = attention
        terminal.failure = failure
        terminal.createdAt = Date.now.addingTimeInterval(-1_800)
        return terminal
    }

    static let buildOutput = """
        $ make test
        Compiling 42 files
        Test Suite 'PeeringKitTests' started
        Test Suite 'PeeringKitTests' passed
        Executed 214 tests, with 0 failures in 3.2 seconds
        $
        """

    static let serverOutput = """
        Last login: Mon Dec 7 09:14:02 on ttys001
        admin@build:~$ docker ps
        NAMES        STATUS          PORTS
        api          Up 3 days       8080/tcp
        postgres     Up 3 days       5432/tcp
        admin@build:~$
        """

    static let commands: [SSHQuickCommand] = [
        SSHQuickCommand(title: "Deploy", command: "make deploy"),
        SSHQuickCommand(title: "Logs", command: "tail -f /var/log/app.log"),
        SSHQuickCommand(title: "", command: "docker ps --format '{{.Names}}'")
    ]

    static let forwards: [SSHPortForward] = [
        SSHPortForward(label: "Postgres", localPort: 5432, remoteHost: "127.0.0.1", remotePort: 5432),
        SSHPortForward(label: "Dashboard", localPort: 8080, remoteHost: "127.0.0.1", remotePort: 80, isEnabled: false)
    ]

    static let hosts: [SSHHost] = [
        SSHHost(
            name: "Build server",
            hostname: "build.example.net",
            username: "admin",
            lastConnectedAt: Date.now.addingTimeInterval(-7_200),
            forwards: forwards
        ),
        SSHHost(
            name: "Staging",
            hostname: "staging.example.com",
            port: 2222,
            username: "deploy",
            lock: .passcode
        ),
        SSHHost(hostname: "192.168.1.20", username: "pi")
    ]

    @MainActor
    static func sshModel(hosts: [SSHHost] = hosts) -> SSHModel {
        let model = SSHModel()
        model.hosts = hosts
        model.saved = hosts
        return model
    }

    static let key: SSHKeyPair? = try? SSHKeyPair.generate(comment: "phone@preview")

    static let failure = TerminalAssist.FailureExplanation(
        cause: "The port is already in use by another process.",
        fix: "lsof -i :8080"
    )
}
#endif
