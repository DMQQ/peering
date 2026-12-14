package pl.dmq.peering.session.controller

import pl.dmq.peering.session.clipboard.ClipboardContent
import pl.dmq.peering.session.clipboard.ClipboardDirection
import pl.dmq.peering.session.clipboard.ClipboardHistory
import pl.dmq.peering.session.clipboard.ClipboardImageFrames
import pl.dmq.peering.session.clipboard.ClipboardPush

/** Sends pictures to the computer's clipboard as numbered runs of frames, so the pieces of two pictures are never mixed. */
internal class ClipboardImageSender(private val writer: WriterLoop, private val history: ClipboardHistory) {
    private var frameId = 0L

    fun send(png: ByteArray): ClipboardPush {
        frameId += 1
        return when (val built = ClipboardImageFrames.build(png, frameId)) {
            is ClipboardImageFrames.Refused -> built.reason
            is ClipboardImageFrames.Ready -> {
                built.frames.forEach(writer::enqueue)
                history.record(ClipboardContent.Image(png), ClipboardDirection.TO_COMPUTER)
                ClipboardPush.Sent
            }
        }
    }
}
