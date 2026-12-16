package pl.dmq.peering.feature.share

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.util.UUID

/** Where the bytes of a share come from. The real one is the content resolver; a test hands over bytes. */
internal interface SharedContent {
    /** The name the sender gave [address], or null when it gave none. */
    fun nameOf(address: String): String?

    /** Throws [IOException] or [SecurityException] when the sender no longer lets it be read. */
    fun open(address: String): InputStream
}

/** A shared document copied into this app's cache, which [address] reads without the sender's grant. */
internal data class StagedShare(val address: String, val name: String, val file: File, val bytes: Long)

internal enum class StageFailureReason { UNREADABLE, TOO_LARGE, NO_ROOM }

internal data class StageFailure(val name: String, val reason: StageFailureReason)

internal data class StageResult(val staged: List<StagedShare>, val failures: List<StageFailure>)

/**
 * Copies each shared document into [folder] as soon as it arrives, so the sender's read grant need not last until a computer
 * is connected and a folder chosen. Every copy lives in a folder of its own under its own name, which is what the computer
 * receives. A copy over [perFileLimit], or one that would take the whole over [totalLimit], is refused and removed.
 */
internal class SharedStaging(
    private val folder: File,
    private val content: SharedContent,
    private val addressOf: (File) -> String,
    private val perFileLimit: Long,
    private val totalLimit: Long,
) {
    /** Copies [addresses] one after another. [alreadyStaged] is the bytes held by earlier shares, which count against the total. */
    suspend fun stage(addresses: List<String>, alreadyStaged: Long): StageResult {
        val staged = mutableListOf<StagedShare>()
        val failures = mutableListOf<StageFailure>()
        var held = alreadyStaged
        for (address in addresses) {
            val name = content.nameOf(address)?.takeIf { it.isNotBlank() } ?: address.substringBefore('?').substringAfterLast('/')
            when (val outcome = copy(address, safeName(name), held)) {
                is Copied.Done -> {
                    staged += outcome.share
                    held += outcome.share.bytes
                }
                is Copied.Refused -> failures += StageFailure(name.ifBlank { FALLBACK_NAME }, outcome.reason)
            }
        }
        return StageResult(staged, failures)
    }

    fun delete(shares: List<StagedShare>) {
        shares.forEach { it.file.parentFile?.deleteRecursively() }
    }

    /** Removes copies older than [maxAgeMillis]: what a process that died mid-share left behind. Newer ones may belong to a share arriving now. */
    fun sweep(nowMillis: Long, maxAgeMillis: Long) {
        folder.listFiles().orEmpty()
            .filter { nowMillis - it.lastModified() >= maxAgeMillis }
            .forEach { it.deleteRecursively() }
    }

    private sealed interface Copied {
        data class Done(val share: StagedShare) : Copied

        data class Refused(val reason: StageFailureReason) : Copied
    }

    private suspend fun copy(address: String, name: String, held: Long): Copied {
        val directory = File(folder, UUID.randomUUID().toString())
        if (!directory.mkdirs()) return Copied.Refused(StageFailureReason.NO_ROOM)
        val file = File(directory, name)
        try {
            val input = try {
                content.open(address)
            } catch (failure: IOException) {
                return refuse(directory, StageFailureReason.UNREADABLE)
            } catch (failure: SecurityException) {
                return refuse(directory, StageFailureReason.UNREADABLE)
            }
            return input.use { transfer(it, file, directory, address, name, held) }
        } catch (cancelled: CancellationException) {
            directory.deleteRecursively()
            throw cancelled
        }
    }

    private suspend fun transfer(input: InputStream, file: File, directory: File, address: String, name: String, held: Long): Copied {
        var total = 0L
        val buffer = ByteArray(BUFFER_BYTES)
        try {
            file.outputStream().use { output ->
                while (true) {
                    currentCoroutineContext().ensureActive()
                    val read = try {
                        input.read(buffer)
                    } catch (failure: IOException) {
                        return refuse(directory, StageFailureReason.UNREADABLE)
                    } catch (failure: SecurityException) {
                        return refuse(directory, StageFailureReason.UNREADABLE)
                    }
                    if (read < 0) break
                    total += read
                    if (total > perFileLimit) return refuse(directory, StageFailureReason.TOO_LARGE)
                    if (held + total > totalLimit) return refuse(directory, StageFailureReason.NO_ROOM)
                    output.write(buffer, 0, read)
                }
            }
        } catch (failure: IOException) {
            // Only a write reaches here: reads are caught above, so the cache is full or gone.
            return refuse(directory, StageFailureReason.NO_ROOM)
        }
        return Copied.Done(StagedShare(addressOf(file), name, file, total))
    }

    private fun refuse(directory: File, reason: StageFailureReason): Copied {
        directory.deleteRecursively()
        return Copied.Refused(reason)
    }

    private companion object {
        const val BUFFER_BYTES = 32 * 1024
    }
}

private const val FALLBACK_NAME = "shared file"
private const val NAME_LIMIT = 120

/** [name] as a file name that stays inside its folder and survives every file system: no separators or control characters, no leading dots, and its end kept when it is long. */
internal fun safeName(name: String): String {
    val cleaned = name
        .map { if (it.isISOControl() || it in "\\/:*?\"<>|") '_' else it }
        .joinToString("")
        .trim()
        .trimStart('.')
        .takeLast(NAME_LIMIT)
        .trim()
    return cleaned.ifEmpty { FALLBACK_NAME }
}
