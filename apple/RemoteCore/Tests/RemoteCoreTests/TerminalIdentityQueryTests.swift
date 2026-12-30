import Foundation
import RemoteCore
import Testing

struct TerminalIdentityQueryTests {
    private func count(_ reads: String...) -> Int {
        var query = TerminalIdentityQuery()
        return reads.reduce(0) { $0 + query.receive(Data($1.utf8)) }
    }

    /// What fish 4.10 writes before its first prompt.
    @Test func fishAsksOnceAmongItsOtherQuestions() {
        #expect(count("\u{1B}[?u\u{1B}[>0q\u{1B}]11;?\u{1B}\\\u{1B}[?1049h\u{1B}P+q696e646e\u{1B}\\\u{1B}[?1049l\u{1B}[0c") == 1)
    }

    @Test func theShortFormAsksToo() {
        #expect(count("\u{1B}[c") == 1)
    }

    @Test func aQuestionSplitAcrossReadsIsHeard() {
        #expect(count("prompt \u{1B}", "[", "0", "c") == 1)
    }

    @Test func eachQuestionCounts() {
        #expect(count("\u{1B}[c text \u{1B}[0c") == 2)
    }

    @Test(arguments: ["\u{1B}[>c", "\u{1B}[=c", "\u{1B}[?62;22c", "\u{1B}[10c", "\u{1B}[6n", "[0c", "\u{1B}[0mc", "\u{1B}[0Kc"])
    func otherSequencesAreNotTheQuestion(output: String) {
        #expect(count(output) == 0)
    }

    /// The answer is typed into the shell; a program that echoes it must not be answered again, forever.
    @Test func theAnswerIsNotItselfAQuestion() {
        var query = TerminalIdentityQuery()
        #expect(query.receive(TerminalIdentityQuery.answer) == 0)
    }
}
