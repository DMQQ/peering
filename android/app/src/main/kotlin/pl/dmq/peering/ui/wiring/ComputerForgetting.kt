package pl.dmq.peering.ui.wiring

import pl.dmq.peering.session.hosts.UnpairDelivery
import pl.dmq.peering.session.ports.PinStore

/** Unpairs a computer at both ends: it is asked to forget this phone, now or when it is next on this network, and everything kept here about it goes. */
internal class ComputerForgetting(
    private val pins: PinStore,
    private val holder: SessionHolder,
    private val unpairs: UnpairDelivery,
    private val records: ComputerRecords,
) {
    /** False when the pin could not be taken away, and then nothing else has changed. */
    fun forget(hostId: String): Boolean {
        val publicKey = pins.pin(hostId)
        if (!pins.remove(hostId)) return false
        val open = holder.release(hostId)
        if (publicKey != null) {
            unpairs.owe(hostId, publicKey, farewell = open?.let { it::closeForgetting })
        } else {
            open?.close()
        }
        records.erase(hostId)
        return true
    }
}
