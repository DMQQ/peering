package pl.dmq.peering.session.controller

import pl.dmq.peering.session.clipboard.ClipboardContent
import pl.dmq.peering.session.clipboard.ClipboardDirection
import pl.dmq.peering.session.clipboard.ClipboardHistory
import pl.dmq.peering.session.files.FileOfferInbox
import pl.dmq.peering.wire.FrontmostApp
import pl.dmq.peering.wire.HostSettings
import pl.dmq.peering.wire.NoticePayload

/** What the host last reported on one link. Written by the link's coroutine, read when the state is published. */
internal class HostReports(private val history: ClipboardHistory) {
    /** The notice the host last set, or null when none stands. */
    @Volatile
    var notice: String? = null
        private set

    /** The notice the host last set with its code and display ids, or null when none stands. */
    @Volatile
    var hostNotice: NoticePayload? = null
        private set

    /** The display a password prompt outside the picture is on, or null when none stands. */
    @Volatile
    var passwordPromptDisplayId: Long? = null
        private set

    /** What the prompt outside the picture says, in the host's words, or null when it sent none or none stands. */
    @Volatile
    var passwordPromptText: String? = null
        private set

    /** What the host last sent for a clipboard request, or null before one answered. */
    @Volatile
    var clipboard: ClipboardContent? = null
        private set

    /** Where the computer last said its pointer is. The serial counts reports, so a repeat still registers. */
    @Volatile
    var pointer: HostPointer? = null
        private set

    /** Whether the computer's focus is on a text field, or null before it said. */
    @Volatile
    var textFocus: HostTextFocus? = null
        private set

    /** What the focused field last held, or null before the computer said. */
    @Volatile
    var field: HostField? = null
        private set

    /** The application in front on the computer, or null before it said. */
    @Volatile
    var frontmostApp: FrontmostApp? = null
        private set

    /** The computer app's settings, or null before it reported any. */
    @Volatile
    var settings: HostSettings? = null
        private set

    /** Shows a change the phone just sent, until the computer's report corrects it. */
    fun showPatch(patch: HostSettings) {
        settings = settings?.applying(patch)
    }

    /** The files the computer offered that the person has not answered. */
    val fileOffers = FileOfferInbox()

    fun apply(event: SessionEvent) {
        when (event) {
            is SessionEvent.Notice -> notice = event.message
            is SessionEvent.HostNotice -> hostNotice = event.notice
            is SessionEvent.HostPasswordPrompt -> {
                passwordPromptDisplayId = event.displayId
                passwordPromptText = event.text
            }
            is SessionEvent.HostClipboard -> {
                clipboard = event.content
                history.record(event.content, ClipboardDirection.FROM_COMPUTER)
            }
            is SessionEvent.HostPointerMoved -> pointer = HostPointer(event.point, (pointer?.serial ?: 0) + 1)
            is SessionEvent.HostTextFocus -> {
                textFocus = HostTextFocus(event.focus.isEditable, (textFocus?.serial ?: 0) + 1)
                field = null
            }
            is SessionEvent.HostFieldState -> field = HostField(event.state.clamped(), (field?.serial ?: 0) + 1)
            is SessionEvent.HostFrontmostApp -> frontmostApp = event.app
            is SessionEvent.HostSettingsReported -> settings = event.settings
            is SessionEvent.HostFileOffer -> fileOffers.add(event.offer)
            else -> Unit
        }
    }
}
