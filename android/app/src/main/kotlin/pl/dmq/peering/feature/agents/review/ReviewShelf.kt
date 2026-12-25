package pl.dmq.peering.feature.agents.review

import androidx.compose.runtime.staticCompositionLocalOf
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import pl.dmq.peering.session.agent.changes.ReviewComment
import pl.dmq.peering.session.agent.changes.ReviewFilter
import pl.dmq.peering.session.agent.changes.ReviewFilterStore
import pl.dmq.peering.session.ports.KeyValueStore

/** Provided by the agents route, so the chat's Changes and To review see the same [ReviewShelf]. */
val LocalReviewShelf = staticCompositionLocalOf { ReviewShelf() }

/** What To review and every chat's Changes share: the filter, and the comments not yet sent, by chat. */
class ReviewShelf(store: KeyValueStore? = null) {
    private val filterStore = store?.let { ReviewFilterStore(it) }
    private val filterState = MutableStateFlow(filterStore?.load() ?: ReviewFilter())
    private val commentState = MutableStateFlow<Map<String, List<ReviewComment>>>(emptyMap())
    private var lastCommentId = 0L

    val filter: StateFlow<ReviewFilter> = filterState.asStateFlow()

    val comments: StateFlow<Map<String, List<ReviewComment>>> = commentState.asStateFlow()

    fun setFilter(filter: ReviewFilter) {
        filterState.value = filter
        filterStore?.save(filter)
    }

    fun nextCommentId(): Long = ++lastCommentId

    fun comments(chatId: String): List<ReviewComment> = commentState.value[chatId].orEmpty()

    fun setComments(chatId: String, comments: List<ReviewComment>) =
        commentState.update { if (comments.isEmpty()) it - chatId else it + (chatId to comments) }
}
