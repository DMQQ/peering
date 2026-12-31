package pl.dmq.peering.session.files

import pl.dmq.peering.wire.RemoteFileOperation
import pl.dmq.peering.wire.TerminalEvent
import pl.dmq.peering.wire.TerminalRequest

/** Folds the computer's answers to creates, renames, deletes and uploads into the browser, then refreshes the folder. */
internal object FileChangeReducer {
    fun start(browserID: String, state: FileBrowserState, operations: List<RemoteFileOperation>): FileBrowserStep {
        if (operations.isEmpty() || state.changes.isRunning) return FileBrowserStep(state)
        return FileBrowserStep(
            state.copy(changes = FileChanges(queue = operations)),
            listOf(TerminalRequest.ChangeFile(browserID, operations.first())),
        )
    }

    fun dismissFailures(state: FileBrowserState): FileBrowserStep {
        val upload = if (state.upload is FileUpload.Failed || state.upload is FileUpload.Done) FileUpload.Idle else state.upload
        val folder = state.folderUpload?.takeIf { it.isRunning }
        return FileBrowserStep(state.copy(changes = state.changes.copy(failure = null), upload = upload, folderUpload = folder))
    }

    fun done(browserID: String, state: FileBrowserState, event: TerminalEvent.FileOperationDone): FileBrowserStep {
        val head = state.changes.inFlight ?: return FileBrowserStep(state)
        if (FileChanges.pathOf(head) != event.path) return FileBrowserStep(state)
        val rest = state.changes.queue.drop(1)
        val left = state.copy(changes = FileChanges(queue = rest))
        val listing = when (val moved = place(state)?.let(head::folderAfter)) {
            null -> if (rest.isEmpty()) refreshed(browserID, left) else FileBrowserStep(left)
            else -> FileBrowserIntents.list(browserID, left, moved)
        }
        val next = rest.firstOrNull()?.let { TerminalRequest.ChangeFile(browserID, it) }
        return FileBrowserStep(listing.state, listing.requests + listOfNotNull(next))
    }

    /** The folder the person is on, which is the one asked for from the moment they opened it. */
    private fun place(state: FileBrowserState): String? =
        if (state.listingLoading || state.listing == null) state.askedPath else state.listing.path

    fun failed(browserID: String, state: FileBrowserState, event: TerminalEvent.FileOperationFailure): FileBrowserStep {
        val head = state.changes.inFlight ?: return FileBrowserStep(state)
        if (FileChanges.pathOf(head) != event.path) return FileBrowserStep(state)
        return refreshed(browserID, state.copy(changes = FileChanges(failure = event.message)))
    }

    fun uploadEvent(browserID: String, state: FileBrowserState, event: TerminalEvent): FileBrowserStep {
        val save = state.save?.takeIf { it.isSaving && it.path == UploadPlan.outcome(event)?.path }
        if (save != null) return saved(browserID, state, save, UploadPlan.outcome(event))
        val running = state.upload as? FileUpload.Running ?: return FileBrowserStep(state)
        val outcome = UploadPlan.outcome(event)?.takeIf { it.path == running.path } ?: return FileBrowserStep(state)
        return when (outcome) {
            is UploadOutcome.Written -> refreshed(browserID, state.copy(upload = FileUpload.Done(running.path)))
            is UploadOutcome.Failed ->
                FileBrowserStep(state.copy(upload = FileUpload.Failed(running.path, UploadFailure.Host(outcome.message))))
        }
    }

    private fun saved(browserID: String, state: FileBrowserState, save: FileSave, outcome: UploadOutcome?): FileBrowserStep {
        if (outcome is UploadOutcome.Failed) {
            return FileBrowserStep(state.copy(save = save.copy(isSaving = false, failure = outcome.message)))
        }
        val preview = state.preview?.let {
            if (it.path == save.path) it.copy(contents = save.bytes, totalBytes = save.bytes.size.toLong()) else it
        }
        return refreshed(browserID, state.copy(save = null, preview = preview))
    }

    private fun refreshed(browserID: String, state: FileBrowserState): FileBrowserStep {
        val folder = state.listing?.path ?: return FileBrowserStep(state)
        // Another folder is already on its way, and listing this one again would pull the person back out of it.
        if (state.listingLoading && state.askedPath != folder) return FileBrowserStep(state)
        return FileBrowserIntents.list(browserID, state, folder)
    }
}
