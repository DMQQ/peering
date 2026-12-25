package pl.dmq.peering.session.controller

import pl.dmq.peering.session.history.SessionRecord
import pl.dmq.peering.session.recovery.LinkRecoveryIndicator
import pl.dmq.peering.session.video.SourceSelection

/** The state as [live] last left it. Reading it all in one place keeps one publish from mixing two moments. */
internal fun SessionUiState.showingLink(
    live: ConnectedLink,
    stage: LinkRecoveryIndicator.Stage?,
    selection: SourceSelection,
    paused: Boolean,
    quality: QualitySource,
): SessionUiState = copy(
    recovery = stage,
    catalogue = live.commands.latestCatalog ?: catalogue,
    activeSource = selection.chosen,
    rememberedMosaic = selection.rememberedMosaic,
    latencyMillis = live.latencyMillis,
    picture = live.pictureState(paused = paused),
    notice = live.reports.notice,
    hostNotice = live.reports.hostNotice,
    passwordPromptDisplayId = live.reports.passwordPromptDisplayId,
    passwordPromptText = live.reports.passwordPromptText,
    hostClipboard = live.reports.clipboard,
    hostPointer = live.reports.pointer,
    hostTextFocus = live.reports.textFocus,
    hostField = live.reports.field,
    phase = phase.withPath(live.path),
    qualityCeiling = QualityCeiling.of(live.path, quality.unlimitedRelay(), quality.powerSaving()),
    directPath = live.directPathState,
    movedPath = live.movedPath,
    videoStream = live.videoStream,
    hostVersions = HostVersions.of(live.hello),
    fileOffers = live.reports.fileOffers.offers,
    hostSettings = live.reports.settings,
    frontmostApp = live.reports.frontmostApp,
)

private fun SessionPhase.withPath(path: SessionRecord.Path): SessionPhase =
    if (this is SessionPhase.Ready && this.path != path) copy(path = path) else this
