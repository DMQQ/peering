package pl.dmq.peering.session.pairing

import org.junit.Assert.assertEquals
import org.junit.Test

class PairingCodeEditingTest {
    @Test
    fun typingAppendsAndMovesToTheNextBox() {
        val editing = PairingCodeEditing().type('4').type('2')
        assertEquals("42", editing.text)
        assertEquals(2, editing.selected)
    }

    @Test
    fun aTappedBoxIsRetypedWithoutStartingAgain() {
        val editing = PairingCodeEditing("123456").select(2).type('9')
        assertEquals("129456", editing.text)
        assertEquals(3, editing.selected)
    }

    @Test
    fun deletingTheSelectedDigitLeavesTheSelectionThere() {
        assertEquals(PairingCodeEditing("1245", 2), PairingCodeEditing("12345", 2).deleteBackward())
        assertEquals(PairingCodeEditing("12", 2), PairingCodeEditing("123").deleteBackward())
    }

    @Test
    fun aPasteReplacesEverything() {
        val editing = PairingCodeEditing("11", 0).replace("98 76 54 32")
        assertEquals("987654", editing.text)
        assertEquals(5, editing.selected)
    }

    @Test
    fun aBoxPastTheDigitsCannotBeSelected() {
        assertEquals(2, PairingCodeEditing("12").select(5).selected)
    }
}
