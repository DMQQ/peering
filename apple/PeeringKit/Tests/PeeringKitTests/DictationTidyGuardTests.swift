import Testing

@testable import PeeringKit

@Suite("Accepting the on-device model's tidy of dictation")
struct DictationTidyGuardTests {
    @Test("a tidied sentence replaces what was heard")
    func tidyIsAccepted() {
        #expect(DictationTidyGuard.accepted(heard: "um so open the the terminal please", tidied: "So open the terminal, please.") == "So open the terminal, please.")
    }

    @Test("quotes the model wrapped around its answer are taken off")
    func quotesAreStripped() {
        #expect(DictationTidyGuard.accepted(heard: "hello there", tidied: "\"Hello there.\"") == "Hello there.")
    }

    @Test("an answer instead of a tidy keeps what was heard")
    func answerIsRejected() {
        let heard = "what is the capital of France"
        #expect(DictationTidyGuard.accepted(heard: heard, tidied: "The capital of France is Paris, a city known for its art, food and the Eiffel Tower.") == heard)
    }

    @Test("an empty answer keeps what was heard")
    func emptyIsRejected() {
        #expect(DictationTidyGuard.accepted(heard: "save the file", tidied: "  ") == "save the file")
    }
}
