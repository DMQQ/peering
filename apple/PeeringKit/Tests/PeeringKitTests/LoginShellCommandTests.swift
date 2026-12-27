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
}
