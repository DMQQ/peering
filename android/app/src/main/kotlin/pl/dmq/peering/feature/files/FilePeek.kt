package pl.dmq.peering.feature.files

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import pl.dmq.peering.wire.RemoteDirectoryEntry

/**
 * What a long press on a file shows. Only what the phone can draw from the file's first bytes is fetched: a picture, a
 * PDF or text. A video, a song, an archive or an office document would cost a download to show nothing, so those show a
 * card with the name, size and date instead.
 */
enum class FilePeek {
    CONTENTS,
    CARD,
    ;

    companion object {
        fun of(entry: RemoteDirectoryEntry): FilePeek = when (FileGlyph.of(entry)) {
            FileGlyph.IMAGE, FileGlyph.PDF, FileGlyph.MARKDOWN, FileGlyph.CODE, FileGlyph.TEXT -> CONTENTS
            // No extension is usually a text file: a Makefile, a LICENSE, a dotfile.
            FileGlyph.GENERIC -> if (FileGlyph.extensionOf(entry.name).isEmpty()) CONTENTS else CARD
            else -> CARD
        }
    }
}

/**
 * The file a long press is showing. The browser has one preview slot, so a peek that fetches contents borrows it and
 * gives it back on dismissing; opening keeps it, which is how Open goes straight to the full preview.
 */
internal class FilePeeker(private val port: FileBrowsingPort, private val list: FileListPresenter) {
    var row: FileRowUi? by mutableStateOf(null)
        private set
    private var borrowsPreview = false

    fun show(row: FileRowUi, path: String) {
        this.row = row
        borrowsPreview = !row.isFolder && FilePeek.of(row.entry) == FilePeek.CONTENTS
        if (borrowsPreview) port.preview(path)
    }

    fun dismiss() {
        if (borrowsPreview) port.closePreview()
        borrowsPreview = false
        row = null
    }

    fun open(path: String) {
        val shown = row ?: return
        if (shown.isFolder) list.tap(shown) else if (!borrowsPreview) port.preview(path)
        borrowsPreview = false
        row = null
    }
}

/** The first characters of a text file, enough to fill the peek; drawing a whole large file only slows the press. */
object PeekText {
    const val LIMIT = 4_000

    fun of(lines: List<String>): String = lines.joinToString("\n").take(LIMIT)
}
