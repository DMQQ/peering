package pl.dmq.peering.session.agent.changes

/** One chat's comments waiting to be sent. */
data class ReviewChat(val id: String, val title: String, val comments: List<ReviewComment>)

/** A file of one chat. */
data class ReviewTarget(val chatId: String, val path: String)

/** The wording of a rejection, in the language of the screen it is sent from. */
data class ReviewRejectionWords(
    val intro: String,
    val why: String,
    val files: String,
    val unlisted: (count: Int) -> String,
    val uncommented: String,
    val comments: ReviewPromptWords,
)

/** What "send back to fix" will do: one prompt per chat that owns a selected file. */
data class ReviewRejection(val items: List<Item>) {
    data class Item(
        val chatId: String,
        val title: String,
        val paths: List<String>,
        /** The comments that went into the prompt, to clear once it is sent. */
        val commentIds: Set<Long>,
        val prompt: String,
    )

    val fileCount: Int get() = items.sumOf { it.paths.size }

    companion object {
        /** The most the list of paths may take, so the comments keep the rest of the computer's limit. */
        private const val MAXIMUM_FILE_LIST_BYTES = 16 * 1024
        private const val MAXIMUM_REASON_CHARACTERS = 2000

        fun of(chats: List<ReviewChat>, selection: Set<ReviewTarget>, reason: String, words: ReviewRejectionWords): ReviewRejection =
            ReviewRejection(
                chats.mapNotNull { chat ->
                    val paths = selection.filter { it.chatId == chat.id }.map { it.path }.sortedWith(String.CASE_INSENSITIVE_ORDER)
                    if (paths.isEmpty()) return@mapNotNull null
                    val comments = chat.comments.filter { it.path in paths }
                    Item(chat.id, chat.title, paths, comments.map { it.id }.toSet(), prompt(paths, comments, reason.trim(), words))
                },
            )

        private fun prompt(paths: List<String>, comments: List<ReviewComment>, reason: String, words: ReviewRejectionWords): String {
            val text = StringBuilder(words.intro)
            if (reason.isNotEmpty()) text.append("\n\n").append(words.why).append(' ').append(reason.take(MAXIMUM_REASON_CHARACTERS))
            text.append("\n\n").append(words.files)
            var size = text.toString().toByteArray().size
            var left = 0
            for (path in paths) {
                val line = "\n- $path"
                val lineSize = line.toByteArray().size
                if (left > 0 || size + lineSize > MAXIMUM_FILE_LIST_BYTES) {
                    left++
                    continue
                }
                text.append(line)
                size += lineSize
            }
            if (left > 0) text.append('\n').append(words.unlisted(left))
            val commented = comments.map { it.path }.toSet()
            val closing = if (paths.any { it !in commented }) "\n\n" + words.uncommented else ""
            if (comments.isNotEmpty()) {
                val room = ReviewPrompt.MAXIMUM_BYTES - text.toString().toByteArray().size - closing.toByteArray().size - 2
                text.append("\n\n").append(ReviewPrompt.text(comments, words.comments, room))
            }
            return text.append(closing).toString()
        }
    }
}

/** What "send all issues" will do: one prompt per chat, each with only that chat's comments. */
data class ReviewSendPlan(val items: List<Item>) {
    data class Item(val chatId: String, val title: String, val commentCount: Int, val prompt: String)

    val commentCount: Int get() = items.sumOf { it.commentCount }

    companion object {
        fun of(chats: List<ReviewChat>, words: ReviewPromptWords): ReviewSendPlan = ReviewSendPlan(
            chats.filter { it.comments.isNotEmpty() }.map { Item(it.id, it.title, it.comments.size, ReviewPrompt.text(it.comments, words)) },
        )
    }
}
