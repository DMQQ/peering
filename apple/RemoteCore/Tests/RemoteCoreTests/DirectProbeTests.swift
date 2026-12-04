import Foundation
import Testing

@testable import RemoteCore

struct DirectProbeTests {
    @Test("a question is answered with the same twelve bytes of identity and a different tag")
    func aQuestionIsAnswered() throws {
        let question = DirectProbe.request()
        let answer = try #require(DirectProbe.reply(to: question))
        #expect(question.count == 12)
        #expect(answer.count == 12)
        #expect(answer.dropFirst(4) == question.dropFirst(4))
        #expect(DirectProbe.isReply(answer))
        #expect(!DirectProbe.isReply(question))
    }

    @Test("an answer is not answered, and neither is anything that is not a question")
    func onlyQuestionsAreAnswered() {
        let answer = DirectProbe.reply(to: DirectProbe.request())!
        #expect(DirectProbe.reply(to: answer) == nil)
        #expect(DirectProbe.reply(to: Data([0])) == nil)
        #expect(DirectProbe.reply(to: Data(repeating: 0xC0, count: 12)) == nil)
    }

    @Test("a question never looks like a QUIC packet, whose fixed bit is set")
    func aQuestionIsNotQuic() {
        #expect(DirectProbe.request().first.map { $0 & 0x40 == 0 } == true)
    }
}
