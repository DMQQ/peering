import Testing

@testable import PeeringKit

@Suite struct PairingCodeEditingTests {
    @Test func aDigitTypedAfterDeletingTheLastOneFillsTheClearedBox() {
        var code = PairingCodeEditing()
        for digit in "123" { code.type(digit) }
        code.deleteBackward()
        code.type("1")
        #expect(code.text == "121")
    }

    @Test func deletingKeepsTheSelectionOnTheBoxJustCleared() {
        var code = PairingCodeEditing(text: "1234")
        code.deleteBackward()
        code.deleteBackward()
        #expect(code.text == "12")
        #expect(code.selected == 2)
    }

    @Test func deletingInTheMiddleClosesTheGapAndKeepsTheSelection() {
        var code = PairingCodeEditing(text: "1234")
        code.select(1)
        code.deleteBackward()
        #expect(code.text == "134")
        #expect(code.selected == 1)
    }

    @Test func aFullCodeCanLoseItsLastDigitAndTakeANewOne() {
        var code = PairingCodeEditing(text: "123456")
        code.deleteBackward()
        code.type("9")
        #expect(code.text == "123459")
    }

    @Test func retypingAFilledBoxOverwritesIt() {
        var code = PairingCodeEditing(text: "123456")
        code.select(2)
        code.type("0")
        #expect(code.text == "120456")
    }
}
