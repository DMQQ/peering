import Testing
@testable import PeeringKit

@Suite struct TerminalAssistTests {
    @Test func readsCauseAndFix() {
        let explanation = TerminalAssist.explanation(from: "CAUSE: The folder does not exist.\nFIX: `mkdir -p build`")
        #expect(explanation == TerminalAssist.FailureExplanation(cause: "The folder does not exist.", fix: "mkdir -p build"))
    }

    @Test func fixNoneLeavesNoCommand() {
        #expect(TerminalAssist.explanation(from: "cause: Network is down.\nFIX: none")?.fix == nil)
    }

    @Test func answerWithoutCauseShowsNothing() {
        #expect(TerminalAssist.explanation(from: "Sure! Here is some help.") == nil)
    }

    @Test func commandLosesFencesAndPromptSign() {
        #expect(TerminalAssist.command(from: "```sh\n$ du -sh ~/Downloads/* | sort -h\n```") == "du -sh ~/Downloads/* | sort -h")
    }

    @Test func emptyAnswerIsNoCommand() {
        #expect(TerminalAssist.command(from: "  \n") == nil)
    }

    @Test func failurePromptKeepsOnlyTheEndOfTheOutput() {
        let output = (1...50).map { "line \($0)" }
        let prompt = TerminalAssist.failurePrompt(command: "make", exitStatus: 2, outputLines: output, platform: .mac)
        #expect(prompt.contains("line 50"))
        #expect(!prompt.contains("line 20\n"))
        #expect(prompt.contains("Command: make"))
    }

    @Test func windowsPromptNamesPowerShell() {
        #expect(TerminalAssist.wordsPrompt(request: "list files", platform: .windows).contains("PowerShell"))
    }
}
