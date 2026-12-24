package pl.dmq.peering

import android.app.Application
import android.content.Context
import android.util.Log
import java.io.File
import java.io.IOException
import java.util.concurrent.Executors
import pl.dmq.peering.feature.settings.LogArchive
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import pl.dmq.peering.feature.files.GalleryStore
import pl.dmq.peering.feature.share.ShareReconnect
import pl.dmq.peering.feature.share.SharedUploads
import pl.dmq.peering.feature.share.sharedUploadsFor
import pl.dmq.peering.platform.PlatformLog
import pl.dmq.peering.ui.FeatureWiring
import pl.dmq.peering.ui.displayName
import pl.dmq.peering.ui.wiring.HubDependencies

class PeeringApplication : Application() {
    val graph: AppGraph by lazy { AppGraph(this) }

    /** This app's own log lines, for the export in Help. */
    internal val logArchive by lazy { LogArchive(File(filesDir, "logs")) }
    private val logWriter = Executors.newSingleThreadExecutor()

    /** What the hub's activity reads; null until [onCreate] has built the wiring. */
    internal var hubDependencies: HubDependencies? = null
        private set

    /** The wiring the screens share; null until [onCreate] has built it. */
    internal var wiring: FeatureWiring? = null
        private set

    /** Work that outlives any one screen, such as a save to the gallery the phone was turned during. */
    internal lateinit var scope: CoroutineScope
        private set

    /** Documents another app shared, waiting for a computer and a folder. */
    internal lateinit var sharedUploads: SharedUploads
        private set

    /** Connecting to the last used computer for a share that arrived with none open. */
    internal val shareReconnect = ShareReconnect()

    /** Whether the hub is on top of the main activity, which then stays unlocked when it stops. */
    internal var hubOpen = false

    override fun onCreate() {
        super.onCreate()
        PlatformLog.enabled = BuildConfig.DEBUG
        DebugLog.archive = { line -> logWriter.execute { keepLogLine(line) } }
        val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate + survivableErrorHandler())
        this.scope = scope
        sharedUploads = sharedUploadsFor(this, scope)
        scope.launch(Dispatchers.IO) { sharedUploads.sweep(System.currentTimeMillis()) }
        scope.launch(Dispatchers.IO) { deleteStaleGalleryItems() }
        val preferences = getSharedPreferences(MainActivity.PREFERENCES_NAME, Context.MODE_PRIVATE)
        val wiring = FeatureWiring(graph, scope, preferences)
        this.wiring = wiring
        wiring.install()
        hubDependencies = HubDependencies(
            wiring.holder.active,
            wiring.drafts,
            wiring.folderRecents,
            wiring.clock,
            hostNameOf = { current -> current.target.hostId?.let(wiring::displayName) },
            endSession = wiring.holder::end,
        )
    }

    private fun keepLogLine(line: String) {
        try {
            logArchive.append(line)
        } catch (failure: IOException) {
            // Not through DebugLog, which would come back here.
            Log.w(TAG, "a log line was not kept: ${failure.javaClass.simpleName}")
        }
    }

    private fun deleteStaleGalleryItems() {
        try {
            GalleryStore.deleteStalePending(contentResolver, packageName)
        } catch (failure: Exception) {
            DebugLog.w(TAG, { "deleting stale gallery items failed" }, failure)
        }
    }
}

/** The application the screens run in. */
internal val Context.peeringApplication: PeeringApplication get() = applicationContext as PeeringApplication

private const val TAG = "PeeringApplication"
