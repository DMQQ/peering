import Foundation
import Testing
@testable import PeeringKit

struct LoginShellCommandTests {
    @Test(arguments: [
        "command -v claude",
        "echo \"double\" 'single'",
        "echo $HOME ${PATH} $(id -un)",
        "echo one\necho two",
        "",
    ])
    func theScriptIsOneArgumentHandedOverAsWritten(script: String) {
        #expect(LoginShellCommand.arguments(running: script) == ["-l", "-i", "-c", "printf '<PEERING>\\n'; " + script])
    }

    @Test func theShellInThePasswordDatabaseComesBeforeTheEnvironment() {
        #expect(LoginShellCommand.shellPath(passwordEntry: "/opt/homebrew/bin/fish", environment: "/bin/bash") == "/opt/homebrew/bin/fish")
    }

    @Test func theEnvironmentIsUsedWhenThePasswordDatabaseNamesNoShell() {
        #expect(LoginShellCommand.shellPath(passwordEntry: nil, environment: "/bin/bash") == "/bin/bash")
        #expect(LoginShellCommand.shellPath(passwordEntry: "", environment: "/bin/bash") == "/bin/bash")
    }

    @Test func zshIsTheShellWhenNothingNamesOne() {
        #expect(LoginShellCommand.shellPath(passwordEntry: nil, environment: nil) == "/bin/zsh")
        #expect(LoginShellCommand.shellPath(passwordEntry: "", environment: "") == "/bin/zsh")
    }

    @Test func whatStartupFilesPrintedBeforeTheCommandIsDropped() {
        let output = "Welcome back\nLast login: today\n<PEERING>\n/usr/local/bin/claude\n"
        #expect(LoginShellCommand.answer(in: output) == "/usr/local/bin/claude\n")
    }

    @Test func aCommandThatPrintedNothingAnswersWithNothing() {
        #expect(LoginShellCommand.answer(in: "banner\n<PEERING>\n") == "")
    }

    @Test func outputWithoutTheMarkerIsKeptWhole() {
        #expect(LoginShellCommand.answer(in: "/usr/local/bin/claude\n") == "/usr/local/bin/claude\n")
    }

    @Test func noOutputAtAllIsNoAnswer() {
        #expect(LoginShellCommand.answer(in: "") == nil)
    }

    @Test func aBannerThatRepeatsTheMarkerLaterDoesNotCutTheAnswer() {
        #expect(LoginShellCommand.answer(in: "<PEERING>\nfirst\n<PEERING>\nsecond\n") == "first\n<PEERING>\nsecond\n")
    }

    /// Run for real: a loop only sh and zsh could read made fish answer nothing, and the Mac then claimed every agent there is.
    @Test(arguments: ["/bin/sh", "/bin/zsh", "/bin/bash", "/opt/homebrew/bin/fish"].filter(FileManager.default.isExecutableFile(atPath:)))
    func everyShellSaysWhichCommandsItHas(shell: String) throws {
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(filePath: shell)
        process.arguments = ["-c", LoginShellCommand.script(naming: ["ls", "no-such-agent", "cat"])]
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        let answer = String(decoding: try output.fileHandleForReading.readToEnd() ?? Data(), as: UTF8.self)
        process.waitUntilExit()
        #expect(LoginShellCommand.names(["ls", "no-such-agent", "cat"], in: answer) == ["ls", "cat"])
    }

    @Test func aBannerLineThatIsNoAgentIsNotOne() {
        #expect(LoginShellCommand.names(["claude", "codex"], in: "Welcome to codex\nclaude\n") == ["claude"])
    }
}
