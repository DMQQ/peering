package pl.dmq.peering.feature.files

import org.junit.Test
import org.junit.Assert.assertEquals

class FilePeekTest {
    @Test
    fun pictures_pdfs_code_and_plain_text_show_what_is_in_them() {
        listOf("photo.HEIC", "diagram.svg", "report.pdf", "notes.md", "main.swift", "data.csv", "Makefile", ".zshrc").forEach { name ->
            assertEquals(name, FilePeek.CONTENTS, FilePeek.of(file(name)))
        }
    }

    @Test
    fun media_archives_and_office_documents_show_a_card_instead_of_a_download() {
        listOf("clip.mov", "song.mp3", "backup.zip", "letter.docx", "budget.xlsx", "slides.key", "tool.bin").forEach { name ->
            assertEquals(name, FilePeek.CARD, FilePeek.of(file(name)))
        }
    }

    @Test
    fun a_folder_is_never_peeked_into() {
        assertEquals(FilePeek.CARD, FilePeek.of(folder("Projects")))
    }

    @Test
    fun a_program_without_an_extension_shows_a_card() {
        assertEquals(FilePeek.CARD, FilePeek.of(file("run", permissions = "-rwxr-xr-x")))
    }
}
