package pl.dmq.peering.ui.kit

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Test

class VectorPathTest {
    /**
     * SVG allows an arc's two flags to run into the next number ("013.046"). Android's path parser does not, and a widget
     * holding such a drawable shows "Can't show content".
     */
    @Test
    fun arcFlagsAreSeparatedInEveryDrawable() {
        val paths = File("src/main/res").walk()
            .filter { it.extension == "xml" && it.parentFile.name.startsWith("drawable") }
            .flatMap { file -> PATH.findAll(file.readText()).map { file.name to it.groupValues[1] } }
            .toList()
        val compact = paths.filter { (_, path) -> ARC.findAll(path).any { !separated(it.groupValues[1]) } }
        assertEquals(emptyList<String>(), compact.map { it.first }.distinct())
    }

    private fun separated(arguments: String): Boolean {
        val numbers = NUMBER.findAll(arguments).map { it.value }.toList()
        return numbers.size % 7 == 0 && numbers.chunked(7).all { it[3] in FLAGS && it[4] in FLAGS }
    }

    private companion object {
        val PATH = Regex("pathData=\"([^\"]*)\"")
        val ARC = Regex("[aA]([^a-df-zA-DF-Z]*)")
        val NUMBER = Regex("[-+]?(\\d+\\.?\\d*|\\.\\d+)([eE][-+]?\\d+)?")
        val FLAGS = setOf("0", "1")
    }
}
