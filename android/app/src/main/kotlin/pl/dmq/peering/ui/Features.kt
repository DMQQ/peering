package pl.dmq.peering.ui

import pl.dmq.peering.session.history.LastActivityStore
import pl.dmq.peering.feature.connect.ConnectUiState
import pl.dmq.peering.feature.ssh.ServersTab
import pl.dmq.peering.feature.ssh.SshHub
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import android.content.SharedPreferences
import android.content.Context
import android.os.Build
import pl.dmq.peering.feature.sessionmode.SessionModeMemory
import pl.dmq.peering.session.screen.dock.DockLayoutStore
import pl.dmq.peering.session.screen.tour.ScreenHints
import pl.dmq.peering.session.history.LaunchResume
import pl.dmq.peering.session.ports.KeyValueStore
import pl.dmq.peering.ui.wiring.AgentAlerts
import pl.dmq.peering.ui.wiring.AgentPreferences
import pl.dmq.peering.ui.wiring.PreferencesDevicePreferences
import pl.dmq.peering.ui.wiring.PreferencesMacroStore
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.asExecutor
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import pl.dmq.peering.feature.stage.CachedMacWallpapers
import pl.dmq.peering.feature.stage.WallpaperFiles
import pl.dmq.peering.AppGraph
import pl.dmq.peering.background.BackgroundWiring
import pl.dmq.peering.background.TrialReminderScheduler
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.distinctUntilChanged
import pl.dmq.peering.widget.WidgetPublisher
import pl.dmq.peering.widget.WidgetSources
import pl.dmq.peering.widget.lastComputer
import pl.dmq.peering.widget.lastConnectedMillis
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.map
import pl.dmq.peering.ui.wiring.PersistedSessionRecords
import pl.dmq.peering.session.ports.Clock
import pl.dmq.peering.feature.scan.CameraQrSource
import pl.dmq.peering.ui.nav.ScreenRegistry
import pl.dmq.peering.platform.audio.ComputerSound
import pl.dmq.peering.ui.wiring.ComputerSoundSink
import pl.dmq.peering.ui.wiring.ControllerHostSettings
import pl.dmq.peering.ui.wiring.ConnectivityNetworkSource
import pl.dmq.peering.ui.wiring.ConnectivityPhoneNetwork
import pl.dmq.peering.ui.wiring.follow
import pl.dmq.peering.ui.wiring.processForeground
import pl.dmq.peering.feature.whatsnew.WhatsNewStore
import pl.dmq.peering.ui.wiring.DevicePower
import pl.dmq.peering.ui.wiring.DiscoveryHostSource
import pl.dmq.peering.ui.wiring.MemoryPressure
import pl.dmq.peering.ui.wiring.HostAliases
import pl.dmq.peering.ui.wiring.PinTrustedHosts
import pl.dmq.peering.ui.wiring.PreferencesComposerDrafts
import pl.dmq.peering.ui.wiring.PreferencesFolderRecents
import pl.dmq.peering.ui.wiring.PreferencesKeyValueStore
import pl.dmq.peering.ui.wiring.PreferencesFirstRunStore
import pl.dmq.peering.ui.wiring.PreferencesSettingsStore
import pl.dmq.peering.ui.wiring.SessionHolder
import pl.dmq.peering.ui.wiring.ComputerForgetting
import pl.dmq.peering.ui.wiring.ComputerRecords
import pl.dmq.peering.ui.wiring.ControlSockets
import pl.dmq.peering.session.controller.QuietForget
import pl.dmq.peering.session.hosts.OwedUnpairs
import pl.dmq.peering.session.files.FolderMemory
import pl.dmq.peering.session.hosts.UnpairDelivery
import pl.dmq.peering.session.agent.guard.AgentGuardStore
import pl.dmq.peering.billing.PlayBilling
import pl.dmq.peering.billing.PlanOverride
import pl.dmq.peering.session.relay.PlanStanding
import pl.dmq.peering.ui.wiring.ConnectGate
import pl.dmq.peering.feature.paywall.RelayAllowanceTracker
import pl.dmq.peering.ui.wiring.PeeringQualitySource
import pl.dmq.peering.ui.wiring.PreferencesRelayUsageStore
import pl.dmq.peering.ui.wiring.relayInUse
import pl.dmq.peering.ui.wiring.sessionPhases
import pl.dmq.peering.ui.wiring.WifiLatencyKeeper
import pl.dmq.peering.platform.net.WifiLatencyLock
import android.net.wifi.WifiManager
import pl.dmq.peering.ui.wiring.FreshTargets
import pl.dmq.peering.ui.wiring.SessionPortsFactory
import pl.dmq.peering.ui.wiring.StorageHealth
import pl.dmq.peering.ui.wiring.TipsStore
import pl.dmq.peering.ui.wiring.soundWanted
import pl.dmq.peering.session.screen.PhoneStreamChoices
import pl.dmq.peering.session.screen.ReportedHostSettings
import pl.dmq.peering.ui.wiring.SessionPresence
import pl.dmq.peering.ui.wiring.SurfacePicture
import pl.dmq.peering.session.clipboard.ClipboardHistory
import pl.dmq.peering.session.clipboard.ClipboardHistoryStore
import pl.dmq.peering.session.hosts.HostMacAddresses
import pl.dmq.peering.session.hosts.HostPictures
import pl.dmq.peering.session.hosts.HostWaiting
import pl.dmq.peering.session.hosts.PersistedHostDirectory
import pl.dmq.peering.session.hosts.RememberedLanAddresses
import pl.dmq.peering.session.relay.PresenceWatch

/** The adapters the screens share, built once for the process. [install] points the tab slots at the real screens. */
@OptIn(ExperimentalCoroutinesApi::class)
internal class FeatureWiring(graph: AppGraph, scope: CoroutineScope, preferences: SharedPreferences) {
    private val writes = graph.preferenceWrites
    val picture = SurfacePicture()
    val wallpapers = CachedMacWallpapers(WallpaperFiles.inCache(graph.applicationContext.cacheDir))
    private val power = DevicePower(graph.applicationContext)
    private val widgets = WidgetPublisher(graph.applicationContext, scope, graph.sessions.clock)

    /** Built when the Servers tab first opens: it reads sealed storage, which the first screen has no use for. */
    val ssh by lazy { SshHub(graph, scope, preferences).also { background.shellCards.follow(it.servers.live) } }

    /** What the Connect tab showed last, so coming back to it starts from that and not from an empty list. */
    var lastConnectState: ConnectUiState? = null
    val qrSource = CameraQrSource()
    val streamChoices = PhoneStreamChoices(PreferencesKeyValueStore(preferences, writes))
    private val reportedSettings = ReportedHostSettings(PreferencesKeyValueStore(preferences, writes))
    val macPasswords = graph.macUnlock.passwords
    val macUnlock = graph.macUnlock.coordinator
    val lastActivity = LastActivityStore(PreferencesKeyValueStore(preferences, writes))
    val launchResume = LaunchResume(PreferencesKeyValueStore(preferences, writes))

    /** A launch puts a session back once, not on every return to the tab. */
    var launchResumed = false

    val storage = StorageHealth(graph, scope)
    /** The tool a card asked for, opened once its session is ready. */
    var pendingTool by mutableStateOf<PendingTool?>(null)
    val network = ConnectivityNetworkSource(graph.applicationContext)
    val clock: Clock = graph.sessions.clock
    val drafts = PreferencesComposerDrafts(preferences)
    val folderRecents = PreferencesFolderRecents(preferences)
    val firstRun = PreferencesFirstRunStore(preferences)
    val settings = PreferencesSettingsStore(preferences)
    val whatsNew = WhatsNewStore(PreferencesKeyValueStore(preferences, writes))
    val devicePrefs = PreferencesDevicePreferences(preferences, Build.MODEL.orEmpty())
    val macros = PreferencesMacroStore(preferences)
    val dockLayouts = DockLayoutStore(PreferencesKeyValueStore(preferences, writes))
    val screenHints = ScreenHints(PreferencesKeyValueStore(preferences, writes))
    val tips = TipsStore(preferences, screenHints)
    val sessionModes = SessionModeMemory(PreferencesKeyValueStore(graph.applicationContext.getSharedPreferences("peering_session_mode", Context.MODE_PRIVATE), writes))
    val applicationFavourites: KeyValueStore =
        PreferencesKeyValueStore(graph.applicationContext.getSharedPreferences("peering_application_favourites", Context.MODE_PRIVATE), writes)
    val deviceId: String = graph.sessions.identity.clientId
    val hostNames = PersistedHostDirectory(PreferencesKeyValueStore(preferences, writes))
    val trusted = PinTrustedHosts(graph.sessions.pins, hostNames, ::forget)
    val hostMacs = HostMacAddresses(PreferencesKeyValueStore(preferences, writes))
    val hostPictures = HostPictures(PreferencesKeyValueStore(preferences, writes))
    val lanAddresses = RememberedLanAddresses(PreferencesKeyValueStore(preferences, writes))
    val tailnetAddresses = RememberedLanAddresses.tailnet(PreferencesKeyValueStore(preferences, writes))
    val hotspotAddresses = RememberedLanAddresses.hotspot(PreferencesKeyValueStore(preferences, writes))
    val phoneNetwork = ConnectivityPhoneNetwork(graph.applicationContext)
    val aliases = HostAliases(PreferencesKeyValueStore(preferences, writes)) { graph.sessions.pins.hostIds().toSet() }
    val discovery = DiscoveryHostSource(graph.sessions.discovery, graph.sessions.pins, hostNames, lanAddresses, aliases, scope, hostMacs, ::forget)
    val waiting: HostWaiting = HostWaiting(scope, discovery.nearbyHosts().map { hosts -> hosts.map { it.id } }) {
        if (connectPaired(it)) pendingSessionView.value = true
    }
    val billing: PlayBilling = PlayBilling(graph.applicationContext, scope, { graph.sessions.identity.publicKey }) { trialDays ->
        background.permission.onNotificationsTurnedOn()
        TrialReminderScheduler.schedule(graph.applicationContext, trialDays)
    }.also { it.connect() }
    val planOverride = PlanOverride(graph.applicationContext)
    val plan: StateFlow<PlanStanding> = combine(planOverride.hasPlan, billing.plan, PlanStanding::of)
        .stateIn(scope, SharingStarted.Eagerly, PlanStanding.of(planOverride.hasPlan.value, billing.plan.value))
    val gate = ConnectGate { plan.value.mustBuy }
    val sessionRecords = PersistedSessionRecords.load(preferences, writes)
    val relayAllowance = RelayAllowanceTracker(
        PreferencesRelayUsageStore(preferences, writes),
        graph.sessions.clock,
        plan,
        scope,
    )
    private val sound = ComputerSound(graph.applicationContext).also { it.follow(scope, devicePrefs.prefs, processForeground()) }
    private val soundWanted = soundWanted(scope, devicePrefs.prefs, processForeground())
    private val quietForget = QuietForget(
        graph.sessions.identity,
        graph.sessions.random,
        ControlSockets(graph.sessions.tls, graph.sessions.quic),
    ) { devicePrefs.prefs.value.deviceName }
    private val unpairs: UnpairDelivery = UnpairDelivery(
        OwedUnpairs(PreferencesKeyValueStore(preferences, writes)),
        graph.sessions.clock,
        scope,
        nearby = { discovery.nearby },
        inUse = { holder.hostsInUse },
        tell = { host, publicKey -> quietForget.tell(host.id, publicKey, host.address) },
    )
    private val clipboardHistory = ClipboardHistory(
        ClipboardHistoryStore(graph.sealedSecrets, PreferencesKeyValueStore(preferences, writes)),
        writes = Dispatchers.IO.limitedParallelism(1).asExecutor(),
    )
    val holder: SessionHolder = SessionHolder(
        SessionPortsFactory(
            graph.sessions,
            ComputerSoundSink(picture, sound),
            sessionRecords.history,
            PeeringQualitySource(settings, plan, power),
            billing,
            lanAddresses,
            tailnetAddresses,
            hotspotAddresses,
            clipboardHistory,
            relayAllowance::relayReportedRemaining,
            wallpaperReceived = { hostId, jpeg ->
                if (hostId in graph.sessions.pins.hostIds()) scope.launch(Dispatchers.IO) {
                    wallpapers.store(hostId, jpeg)
                    widgets.redrawMacs()
                }
            },
            streamChoices = streamChoices,
            soundWanted = soundWanted,
            currentTarget = FreshTargets(discovery::addressOf, lanAddresses, tailnetAddresses, hotspotAddresses, phoneNetwork::current)::refresh,
            agents = AgentPreferences(PreferencesKeyValueStore(preferences, writes)) { devicePrefs.prefs.value.decisionsOnlyAlerts },
        ) { devicePrefs.prefs.value.deviceName },
        hostNames,
        scope,
        hostMacs,
        resume = launchResume,
        unpairs = unpairs,
        pictures = hostPictures,
    )
    private val records = ComputerRecords(
        graph.sessions.pins, hostNames, aliases, hostMacs, listOf(lanAddresses, tailnetAddresses, hotspotAddresses), macPasswords,
        sessionRecords, wallpapers, hostPictures, dockLayouts, folderRecents, sessionModes,
        applications = applicationFavourites,
        folders = FolderMemory(PreferencesKeyValueStore(graph.applicationContext.getSharedPreferences("peering_files", Context.MODE_PRIVATE), writes)),
        guard = AgentGuardStore(PreferencesKeyValueStore(preferences, writes)),
        lastActivity, launchResume, reportedSettings,
        clearRoutines = { scope.launch { widgets.clearRoutines() } },
    )
    private val forgetting: ComputerForgetting = ComputerForgetting(graph.sessions.pins, holder, unpairs, records)
    val hostSettings = ControllerHostSettings(
        holder, streamChoices, reportedSettings, sessionRecords.records.map(::lastComputer), { it in graph.sessions.pins.hostIds() }, scope,
    )
    val background = BackgroundWiring(graph.applicationContext, scope, preferences, holder.active, holder.open, ::displayName, devicePrefs)
    private val wifiLatency = WifiLatencyLock(graph.applicationContext.getSystemService(WifiManager::class.java))

    init {
        // At launch and not when the panel first opens, so an older build's copy does not stay in the preferences.
        scope.launch(Dispatchers.IO) { clipboardHistory.open() }
        scope.launch {
            withContext(Dispatchers.Default) { graph.sessions.pins.hostIds() }
            records.eraseLeftBehind(holder.hostsInUse)
        }
        scope.launch {
            combine(discovery.nearbyHosts(), processForeground()) { _, inForeground -> inForeground }.collect { if (it) unpairs.deliver() }
        }
        scope.launch { relayAllowance.trackSessions(relayInUse(holder.active)) }
        AgentAlerts(graph.applicationContext, holder.open, devicePrefs, processForeground()).start(scope)
        followRelayRemaining(graph.sessions, scope)
        WifiLatencyKeeper(sessionPhases(holder.active), processForeground(), wifiLatency::acquire, wifiLatency::release).start(scope)
        scope.launch {
            power.saving.drop(1).collect { holder.active.value?.controller?.powerSavingChanged() }
        }
        MemoryPressure(graph.applicationContext) { holder.active.value?.controller?.trimMemory() }
        scope.launch { soundWanted.collect { holder.active.value?.controller?.soundWantedChanged() } }
    }

    private val relayPresence = PresenceWatch(
        relay = graph.sessions.newRelayConnect(graph.sessions.newRelaySignalling()),
        hostIds = { graph.sessions.pins.hostIds() },
        clock = graph.sessions.clock,
        scope = scope,
    )
    val presence = SessionPresence(holder, relayPresence)
    internal val pins = graph.sessions.pins

    /** Set by a widget tap that asked for a session; the Connect tab shows it and clears the flag. */
    val pendingSessionView = MutableStateFlow(false)

    init {
        widgets.start(
            WidgetSources(
                trusted = trusted.trustedHosts(),
                connectedHostId = presence.connectedHostId(),
                relay = presence.relayAnswers(),
                active = holder.active,
                open = holder.open,
                lastConnected = sessionRecords.records.map(::lastConnectedMillis),
                pictures = hostPictures.known,
            ),
        )
        scope.launch {
            holder.active
                .flatMapLatest { session -> session?.controller?.state?.map { it.phase } ?: flowOf(null) }
                .distinctUntilChanged()
                .collect { sessionRecords.refresh() }
        }
    }

    private fun forget(hostId: String): Boolean = forgetting.forget(hostId).also { if (it) waiting.forget(hostId) }

    fun install() {
        ScreenRegistry.connect = { ConnectTab(this) }
        ScreenRegistry.servers = { ServersTab(ssh) }
        ScreenRegistry.settings = { SettingsTab(this) }
    }
}
