package pl.dmq.peering.ui

import android.content.Context
import android.os.Build
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalContext
import java.io.File
import java.io.IOException
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import pl.dmq.peering.DebugLog
import pl.dmq.peering.feature.settings.DiagnosticsFacts
import pl.dmq.peering.feature.settings.LogActions
import pl.dmq.peering.feature.settings.SettingsUiState
import pl.dmq.peering.feature.settings.diagnosticsText
import pl.dmq.peering.peeringApplication
import pl.dmq.peering.session.history.SessionRecord
import pl.dmq.peering.ui.wiring.shareFile
import pl.dmq.peering.session.relay.PlanStanding
import pl.dmq.peering.wire.PROTOCOL_VERSION

private const val TAG = "PeeringHelp"

@Composable
internal fun rememberLogActions(): LogActions {
    val context = LocalContext.current
    return remember(context) {
        val archive = context.peeringApplication.logArchive
        LogActions(
            export = { header ->
                val file = withContext(Dispatchers.IO) { context.writeShared(exportName(), archive.export(header)) }
                if (file != null) context.shareFile(file)
                file != null
            },
            clear = {
                try {
                    archive.clear()
                    true
                } catch (failure: IllegalStateException) {
                    DebugLog.w(TAG, { "the log was not cleared" }, failure)
                    false
                }
            },
        )
    }
}

/** A text file in the cache folder the file provider shares from, or null when it could not be written. */
internal fun Context.writeShared(name: String, text: String): File? = try {
    File(cacheDir, "logs").apply { mkdirs() }.resolve(name).apply { writeText(text) }
} catch (failure: IOException) {
    DebugLog.w(TAG, { "a file for sharing was not written" }, failure)
    null
}

private fun exportName(): String = "Peering-logs-${SimpleDateFormat("yyyy-MM-dd'T'HH-mm-ss", Locale.US).format(Date())}.txt"

internal fun diagnostics(wiring: FeatureWiring, state: SettingsUiState, build: String): String {
    val controller = wiring.holder.active.value?.controller
    val session = controller?.state?.value
    return diagnosticsText(
        DiagnosticsFacts(
            appVersion = state.appVersion,
            build = build,
            deviceModel = Build.MODEL,
            androidRelease = Build.VERSION.RELEASE,
            protocolVersion = PROTOCOL_VERSION,
            paidRelay = state.plan == PlanStanding.PAID,
            allowsRelay = state.prefs.allowsRelay,
            deviceId = state.deviceId,
            state = session?.phase?.javaClass?.simpleName ?: "Idle",
            picturePath = session?.movedPath?.name ?: session?.directPath?.javaClass?.simpleName,
            lastFailure = wiring.holder.failure.value?.failure?.javaClass?.simpleName,
            pairedCount = state.trustedHosts.size,
            terminals = controller?.terminals?.state?.value?.tabs?.size ?: 0,
            recentSessions = wiring.sessionRecords.records.value.sortedByDescending { it.startedAt }.take(3).map(::sessionLine),
        ),
    )
}

private fun sessionLine(record: SessionRecord): String {
    val started = SimpleDateFormat("d MMM HH:mm", Locale.US).format(Date(record.startedAt * 1_000))
    val seconds = record.endedAt?.let { "${it - record.startedAt}s" } ?: "open"
    return "$started, ${record.path}, $seconds, ${record.bytesReceived} bytes of video"
}
