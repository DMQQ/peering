package pl.dmq.peering.ssh.model

/** The few lines a server's card shows of its last shell. */
object SshScreenTail {
    const val COUNT = 4
    const val WIDTH = 60

    fun lines(screen: List<String>): List<String> = screen.filter { it.isNotBlank() }.takeLast(COUNT).map { it.take(WIDTH) }
}
