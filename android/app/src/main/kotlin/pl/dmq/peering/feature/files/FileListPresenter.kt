package pl.dmq.peering.feature.files

import kotlinx.coroutines.CoroutineScope
import pl.dmq.peering.session.files.FolderArrangement
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import java.time.ZoneId
import java.time.Instant
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.flow.filter
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import pl.dmq.peering.session.files.FileBrowserState
import pl.dmq.peering.session.files.FilePath
import pl.dmq.peering.session.files.RemoteFileName
import pl.dmq.peering.wire.RemoteDirectoryEntry
import pl.dmq.peering.wire.RemoteEntryKind

/**
 * The folder on screen: what the browser holds, filtered by the search and the hidden-file choice, sorted, with the
 * selection, the open dialog and the progress of whatever the browser is sending or fetching.
 */
class FileListPresenter(
    private val port: FileBrowsingPort,
    private val scope: CoroutineScope,
    /** Set for the computer's own Files screens, which show folders as the Finder does; null for a shell's browser. */
    private val plain: PlainBrowsing? = null,
    private val now: () -> Instant = Instant::now,
    private val zone: () -> ZoneId = ZoneId::systemDefault,
) {
    private val view = MutableStateFlow(ListView())
    private val selection = FileSelection()

    val destination = DownloadDestination(port)

    private val shellReady: Flow<Boolean> = port.shell?.ready ?: flowOf(false)

    val ui: StateFlow<FileListUi> = combine(port.state, port.online, view, shellReady) { browser, online, current, shell ->
        derive(browser, online, current, shell)
    }.stateIn(scope, SharingStarted.Eagerly, derive(port.state.value, port.online.value, view.value, false))

    /** The remembered folder this browser opened in, until its listing arrives or fails. */
    private var restored: String? = null

    init {
        scope.launch {
            port.online.drop(1).filter { it }.collect { port.open(folder()) }
        }
        scope.launch {
            port.state.map { it.listing?.path }.distinctUntilChanged().collect(::arrived)
        }
        scope.launch {
            port.state.map { it.browseFailure != null }.distinctUntilChanged().filter { it }.collect { forgetRestored() }
        }
    }

    /** Lists where this browser starts: the folder it was last in on this computer, or the home folder. */
    fun start() {
        val browser = port.state.value
        if (browser.listing != null || browser.listingLoading) return
        restored = plain?.lastFolder()
        port.open(restored)
    }

    /** A search and the filters belong to the folder they were set in; the order stays. */
    private fun arrived(path: String?) {
        view.update { it.copy(query = "", arrangement = it.arrangement.copy(modifiedToday = false, largeOnly = false)) }
        if (path == null) return
        restored = null
        plain?.remember(path)
    }

    /** A remembered folder that is gone or unreadable falls back to home instead of leaving the browser on an error. */
    private fun forgetRestored() {
        if (restored == null) return
        restored = null
        plain?.forget()
        port.list(null)
    }

    fun setArrangement(arrangement: FolderArrangement) = view.update { it.copy(arrangement = arrangement) }

    fun toggleHidden() = view.update { it.copy(showsHidden = !it.showsHidden) }

    fun setQuery(query: String) = view.update { it.copy(query = query) }

    fun goTo(path: String) {
        clearSelection()
        port.list(path)
    }

    fun refresh() {
        port.list(folder())
    }

    /** The folder on screen, or the one asked for when it could not be listed. */
    private fun folder(): String? = ui.value.path ?: port.state.value.askedPath

    /** One step toward the root, or false when the list is already at one. */
    fun up(): Boolean {
        if (!ui.value.canGoUp) return false
        clearSelection()
        port.up()
        return true
    }

    /** What back means to the list: end a selection, then clear a search, then go up. False when nothing was left to undo. */
    fun back(): Boolean = when {
        ui.value.isSelecting -> true.also { clearSelection() }
        ui.value.query.isNotEmpty() -> true.also { setQuery("") }
        else -> up()
    }

    fun tap(row: FileRowUi) {
        if (ui.value.isSelecting) return toggleSelected(row)
        port.openEntry(row.entry)
    }

    fun toggleSelected(row: FileRowUi) {
        selection.toggle(ui.value.path, row.name)
        view.update { it.copy(selectionVersion = it.selectionVersion + 1) }
    }

    fun selectAll() {
        selection.setAll(ui.value.path, ui.value.entries.map { it.name })
        view.update { it.copy(selectionVersion = it.selectionVersion + 1) }
    }

    fun clearSelection() {
        selection.clear()
        view.update { it.copy(selectionVersion = it.selectionVersion + 1) }
    }

    fun beginCreate(kind: RemoteEntryKind) {
        val folder = kind == RemoteEntryKind.FOLDER
        val suggestion = RemoteFileName.availableName(
            base = if (folder) NEW_FOLDER else NEW_FILE,
            extension = if (folder) "" else ".txt",
            existing = listedNames(),
        )
        val purpose = if (folder) FileDialog.Purpose.NEW_FOLDER else FileDialog.Purpose.NEW_FILE
        view.update { it.copy(dialog = FileDialog.Name(purpose, suggestion)) }
    }

    fun beginRename(entry: RemoteDirectoryEntry) {
        view.update { it.copy(dialog = FileDialog.Name(FileDialog.Purpose.RENAME, entry.name, entry)) }
    }

    fun beginDelete(entries: List<RemoteDirectoryEntry>) {
        if (entries.isNotEmpty()) view.update { it.copy(dialog = FileDialog.ConfirmDelete(entries, port.deletesToTrash)) }
    }

    fun beginDeleteSelected() = beginDelete(selectedEntries())

    /** Types the selected entry's path, quoted, on the command line of the shell in use; the person finishes the line. */
    fun putSelectedPathInShell() {
        selectedEntries().singleOrNull()?.let(::putPathInShell)
    }

    fun putPathInShell(entry: RemoteDirectoryEntry) {
        val shell = port.shell ?: return
        val folder = ui.value.path ?: return
        shell.putPath(FilePath.child(folder, entry.name))
        clearSelection()
    }

    /** Asks before running the selected file, which runs with the person's permissions on the computer. */
    fun beginRunSelected() {
        selectedEntries().singleOrNull()?.let(::beginRun)
    }

    fun beginRun(entry: RemoteDirectoryEntry) {
        if (!entry.isExecutable || port.shell == null) return
        val folder = ui.value.path ?: return
        view.update { it.copy(dialog = FileDialog.ConfirmRun(entry, FilePath.child(folder, entry.name))) }
    }

    fun confirmRun() {
        val dialog = view.value.dialog as? FileDialog.ConfirmRun ?: return
        val folder = ui.value.path
        dismissDialog()
        if (folder != null) port.shell?.run(FilePath.child(folder, dialog.entry.name))
        clearSelection()
    }

    fun editName(text: String) {
        view.update { current ->
            val dialog = current.dialog as? FileDialog.Name ?: return@update current
            current.copy(dialog = dialog.copy(text = text, problem = null))
        }
    }

    fun confirmName() {
        val dialog = view.value.dialog as? FileDialog.Name ?: return
        val name = dialog.text
        val problem = nameProblem(name, dialog.target)
        if (problem != null) return view.update { it.copy(dialog = dialog.copy(problem = problem)) }
        if (dialog.purpose == FileDialog.Purpose.RENAME) {
            dialog.target?.let { port.rename(it, name) }
        } else {
            port.create(name, dialog.kind)
        }
        dismissDialog()
        clearSelection()
    }

    fun confirmDelete() {
        val dialog = view.value.dialog as? FileDialog.ConfirmDelete ?: return
        port.delete(dialog.entries)
        dismissDialog()
        clearSelection()
    }

    fun dismissDialog() = view.update { it.copy(dialog = null) }

    fun dismissFailures() = port.dismissFailures()

    /** Fetches [row], a folder as a zip, once the user has picked where it goes. */
    fun download(row: FileRowUi) {
        destination.ask(FilePath.child(ui.value.path ?: return, row.name), row.isFolder)
    }

    fun downloadSelected() {
        selectedEntries().singleOrNull()?.let { entry ->
            download(FileRowUi(entry, FileGlyph.of(entry), isSelected = true))
        }
    }

    fun cancelDownload() = port.cancelDownload()

    /** [folder] is one chosen from its menu; without it the files go into the folder on screen. */
    fun upload(sources: List<String>, folder: String? = null) {
        if (sources.isNotEmpty()) port.upload(sources, folder)
    }

    fun uploadFolder(tree: String, folder: String? = null) = port.uploadFolder(tree, folder)

    fun cancelUpload() = port.cancelUpload()

    fun selectedEntries(): List<RemoteDirectoryEntry> = ui.value.entries.filter { it.isSelected }.map { it.entry }

    private fun listedNames(): List<String> = port.state.value.listing?.entries?.map { it.name }.orEmpty()

    private fun nameProblem(name: String, target: RemoteDirectoryEntry?): FileDialog.NameProblem? = when {
        !RemoteFileName.isValid(name) -> FileDialog.NameProblem.INVALID
        name != target?.name && listedNames().any { it.equals(name, ignoreCase = true) } -> FileDialog.NameProblem.TAKEN
        else -> null
    }

    private fun derive(browser: FileBrowserState, online: Boolean, current: ListView, shellReady: Boolean): FileListUi =
        FileListDerivation(plain != null, now(), zone(), port.deletesToTrash)
            .derive(browser, online, current, selection.namesFor(browser.listing?.path), shellReady)

    private companion object {
        const val NEW_FOLDER = "New Folder"
        const val NEW_FILE = "New File"
    }
}
