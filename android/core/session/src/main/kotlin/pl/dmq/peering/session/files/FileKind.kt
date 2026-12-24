package pl.dmq.peering.session.files

/** What a browser row shows a file as, read from its name alone: the listing carries no type. */
enum class FileKind {
    FOLDER, IMAGE, VIDEO, AUDIO, ARCHIVE, CODE, DOCUMENT, EXECUTABLE, OTHER;

    companion object {
        private val byExtension: Map<String, FileKind> = buildMap {
            fun put(kind: FileKind, extensions: String) = extensions.split(' ').forEach { put(it, kind) }
            put(IMAGE, "png jpg jpeg gif heic webp svg tiff bmp ico")
            put(VIDEO, "mov mp4 m4v avi mkv webm")
            put(AUDIO, "mp3 m4a wav aac flac aiff")
            put(ARCHIVE, "zip tar gz tgz bz2 xz 7z rar dmg")
            put(CODE, "swift js ts tsx jsx py rb go rs c h m cpp java kt sh zsh json yml yaml toml html css xml sql php")
            put(DOCUMENT, "txt md pdf rtf doc docx pages csv xlsx numbers key pptx log")
        }

        /** Lowercased, without the dot; empty for no extension or a dotfile such as `.env`. */
        fun extensionOf(name: String): String =
            if (name.lastIndexOf('.') > 0) name.substringAfterLast('.').lowercase() else ""

        fun of(name: String, isDirectory: Boolean, isExecutable: Boolean = false): FileKind = when {
            isDirectory -> FOLDER
            else -> byExtension[extensionOf(name)] ?: if (isExecutable) EXECUTABLE else OTHER
        }
    }
}
