package pl.dmq.peering.session.hosts

import org.junit.Assert.assertEquals
import org.junit.Test

class ComputerFrameTest {
    @Test
    fun aMacIsDrawnAsTheModelItNames() {
        val expected = mapOf(
            "MacBook Pro (14-inch, 2023)" to ComputerFrame.MacBook,
            "MacBook Pro (16-inch, 2021)" to ComputerFrame.MacBook,
            "MacBook Pro (14-inch, M5)" to ComputerFrame.MacBook,
            "MacBook Air (M2, 2022)" to ComputerFrame.MacBook,
            "MacBook Air (15-inch, M4, 2025)" to ComputerFrame.MacBook,
            "MacBook Air (M1, 2020)" to ComputerFrame.OlderMacBook,
            "MacBook Pro (13-inch, M2, 2022)" to ComputerFrame.OlderMacBook,
            "MacBook Pro (16-inch, 2019)" to ComputerFrame.OlderMacBook,
            "MacBook (Retina, 12-inch, 2017)" to ComputerFrame.OlderMacBook,
            "MacBookPro16,1" to ComputerFrame.OlderMacBook,
            "MacBookAir9,1" to ComputerFrame.OlderMacBook,
            "MacBook10,1" to ComputerFrame.OlderMacBook,
            "iMac (24-inch, M3, 2023)" to ComputerFrame.IMac,
            "iMac19,1" to ComputerFrame.IMac,
            "iMacPro1,1" to ComputerFrame.IMac,
            "Mac mini (M2, 2023)" to ComputerFrame.MacMini,
            "Macmini8,1" to ComputerFrame.MacMini,
            "Mac Studio (2023)" to ComputerFrame.MacMini,
            "Mac Pro (2023)" to ComputerFrame.MacMini,
            "MacPro7,1" to ComputerFrame.MacMini,
        )
        assertEquals(expected, expected.mapValues { (model, _) -> ComputerFrame.of(model, isWindows = false) })
    }

    /** An app from before the hello named a model, and a name nobody has seen yet. */
    @Test
    fun aMacThatNamesNoKnownModelKeepsTheMacBook() {
        for (model in listOf(null, "", "Mac14,9", "VirtualMac2,1")) {
            assertEquals(model.orEmpty(), ComputerFrame.MacBook, ComputerFrame.of(model, isWindows = false))
        }
    }

    @Test
    fun aWindowsHostIsAPcWhateverItSaysItsModelIs() {
        assertEquals(ComputerFrame.WindowsPc, ComputerFrame.of(null, isWindows = true))
        assertEquals(ComputerFrame.WindowsPc, ComputerFrame.of("iMac19,1", isWindows = true))
    }
}
