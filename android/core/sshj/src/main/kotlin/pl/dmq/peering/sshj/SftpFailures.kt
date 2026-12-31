package pl.dmq.peering.sshj

import net.schmizz.sshj.sftp.Response.StatusCode
import net.schmizz.sshj.sftp.SFTPException
import pl.dmq.peering.ssh.transport.SshFailure
import java.io.IOException

/** Runs one SFTP call, with whatever it throws worded for the user. */
internal inline fun <T> guarded(action: () -> T): T =
    try {
        action()
    } catch (failure: SFTPException) {
        throw SshFailure.Browse(describe(failure))
    } catch (failure: IOException) {
        throw SshFailure.Browse(failure.message ?: "The server did not answer.")
    }

internal fun describe(failure: SFTPException): String = when (failure.statusCode) {
    StatusCode.NO_SUCH_FILE -> "That path does not exist."
    StatusCode.PERMISSION_DENIED -> "The server did not allow that."
    StatusCode.FILE_ALREADY_EXISTS -> "Something with that name already exists."
    else -> failure.message ?: "The server refused that."
}
