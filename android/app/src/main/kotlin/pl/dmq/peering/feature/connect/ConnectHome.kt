package pl.dmq.peering.feature.connect

import pl.dmq.peering.session.history.LastActivity
import pl.dmq.peering.session.hosts.ComputerFrame
import pl.dmq.peering.session.hosts.HostWaiting

/** What the home screen needs from the app beyond the host list: facts about one computer, and where its buttons lead. */
internal data class ConnectHome(
    val facts: (hostId: String) -> MacFacts,
    val hasSavedPassword: (hostId: String) -> Boolean,
    val failure: HomeFailure?,
    val failureText: String?,
    val resume: LastActivity?,
    val onAcknowledgeFailure: () -> Unit,
    val onTakeOver: () -> Unit,
    val onOpenTool: (hostId: String, tool: MacTool) -> Unit,
    val onResume: (LastActivity) -> Unit,
    val onForgetPassword: (hostId: String) -> Unit,
    val onAddMac: () -> Unit,
    /** The stored pairings could not be read, not yet dismissed. */
    val pairingsUnreadable: Boolean = false,
    val onDismissUnreadable: () -> Unit,
    /** Null unless the stored pairings are damaged. */
    val onResetPairings: (() -> Unit)? = null,
    val identityMissing: Boolean = false,
    val tourDue: Boolean = false,
    val onTourSeen: () -> Unit,
    /** The computer being looked for, or the one that did not turn up. */
    val wait: HostWaiting.Wait? = null,
    val onStopWaiting: () -> Unit,
    /** What to draw a computer as; null goes back to the one it says it is. */
    val onPickPicture: (hostId: String, frame: ComputerFrame?) -> Unit,
)
