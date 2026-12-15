import Testing

@testable import RemoteCore

@Suite("Which commands type into the keyboard's owner")
struct RemoteCommandKeystrokeTests {
    @Test("held input for a field that never took the keyboard loses every keystroke and keeps the rest")
    func keystrokesAreDropped() {
        let held: [RemoteCommand] = [
            .keyDown(keyCode: 0, modifiers: []),
            .mouseMove(to: NormalizedPoint(x: 0.5, y: 0.5)),
            .keyUp(keyCode: 0, modifiers: []),
            .textInput("a"),
            .scroll(dx: 0, dy: 1),
        ]
        #expect(held.filter { !$0.isKeystroke } == [.mouseMove(to: NormalizedPoint(x: 0.5, y: 0.5)), .scroll(dx: 0, dy: 1)])
    }
}
