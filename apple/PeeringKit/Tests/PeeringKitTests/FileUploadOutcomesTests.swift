import Testing

@testable import PeeringKit

@Suite("How each upload ended")
struct FileUploadOutcomesTests {
    private let photo = "/Users/me/project/Photo.jpg"
    private let notes = "/Users/me/project/notes.txt"

    @Test("a begun upload is running and has no outcome yet")
    func begunIsRunning() {
        var outcomes = FileUploadOutcomes()
        outcomes.begin(photo)
        #expect(outcomes.isRunning(photo))
        #expect(outcomes.outcome(for: photo) == nil)
    }

    @Test("each way an upload ends is recorded", arguments: [
        FileUploadOutcomes.Outcome.written, .failed("The disk is full."), .cancelled,
    ])
    func endsAreRecorded(_ end: FileUploadOutcomes.Outcome) {
        var outcomes = FileUploadOutcomes()
        outcomes.begin(photo)
        let recorded = outcomes.finish(photo, end)
        #expect(recorded)
        #expect(outcomes.outcome(for: photo) == end)
        #expect(outcomes.isRunning(photo) == false)
    }

    /// The bug: the chat read a flag the file browser shared, so the browser's write ended the chat's attachment.
    @Test("another path ending leaves this upload running")
    func otherPathsDoNotEndThisOne() {
        var outcomes = FileUploadOutcomes()
        outcomes.begin(photo)
        outcomes.begin(notes)
        outcomes.finish(notes, .written)
        #expect(outcomes.isRunning(photo))
        #expect(outcomes.outcome(for: photo) == nil)
    }

    @Test("an end for a path never begun is ignored")
    func unknownPathIgnored() {
        var outcomes = FileUploadOutcomes()
        let recorded = outcomes.finish(photo, .written)
        #expect(recorded == false)
        #expect(outcomes.outcome(for: photo) == nil)
    }

    @Test("a late second answer does not overwrite the first")
    func lateAnswerIgnored() {
        var outcomes = FileUploadOutcomes()
        outcomes.begin(photo)
        outcomes.finish(photo, .cancelled)
        let recorded = outcomes.finish(photo, .written)
        #expect(recorded == false)
        #expect(outcomes.outcome(for: photo) == .cancelled)
    }

    @Test("sending the same path again forgets how the last one ended")
    func retryClearsTheOldOutcome() {
        var outcomes = FileUploadOutcomes()
        outcomes.begin(photo)
        outcomes.finish(photo, .failed("Lost the connection."))
        outcomes.begin(photo)
        #expect(outcomes.outcome(for: photo) == nil)
        #expect(outcomes.isRunning(photo))
    }
}
