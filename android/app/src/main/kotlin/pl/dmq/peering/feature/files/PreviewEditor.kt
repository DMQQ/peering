package pl.dmq.peering.feature.files

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.collect
import kotlinx.coroutines.flow.onEach
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import pl.dmq.peering.session.files.FileBrowserState

/** Text being edited. [isSent] once Save was asked, after which the file matching it ends the edit. */
data class TextDraft(val path: String, val text: String, val isSent: Boolean = false)

/** The editor over the open text file: what is typed, and the save that puts it back. */
internal class PreviewEditor(private val port: FileBrowsingPort, scope: CoroutineScope) {
    private val current = MutableStateFlow<TextDraft?>(null)

    val draft: StateFlow<TextDraft?> = current.asStateFlow()

    init {
        scope.launch { port.state.onEach(::settle).collect() }
    }

    fun begin(path: String, text: String) {
        current.value = TextDraft(path, text)
    }

    fun type(text: String) = current.update { it?.copy(text = text) }

    fun cancel() {
        current.value = null
    }

    fun save() {
        val draft = current.value ?: return
        val preview = port.state.value.preview?.takeIf { it.path == draft.path } ?: return
        val bytes = draft.text.toByteArray()
        if (port.state.value.save?.isSaving == true || bytes.contentEquals(preview.contents)) return
        current.value = draft.copy(isSent = true)
        port.save(draft.path, bytes)
    }

    private fun settle(browser: FileBrowserState) {
        val draft = current.value ?: return
        val preview = browser.preview
        val isSaved = draft.isSent && browser.save == null && preview?.contents?.contentEquals(draft.text.toByteArray()) == true
        if (preview?.path != draft.path || isSaved) current.value = null
    }
}
