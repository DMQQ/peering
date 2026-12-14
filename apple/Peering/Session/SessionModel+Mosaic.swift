import CoreMedia
import PeeringKit
import RemoteCore
import SwiftUI
import UIKit

extension SessionModel {
    // MARK: - The mosaic

    /// The user asking for a mosaic, the only call counted as one shown.
    func showMosaic(_ sources: [CaptureSource]) {
        Analytics.featureUsed(.mosaicShown)
        // A tile that opened nothing last time gets another try: this is the user asking, not the app re-using the arrangement.
        sourcesThatOpenedNothing = []
        arrangeMosaic(sources.map { MosaicChoice(source: $0) })
    }

    /// Asks the Mac for `choices`: a new mosaic, or one already showing laid out again after a resize, removal, rotation or restore.
    /// The canvas is the phone's screen in pixels: a smaller one makes every tile soft before the encoder sees it, and the Mac trims a larger one.
    /// - Parameter remembering: false when restoring, which must not write what it thinned: a window the catalogue merely failed to list would be lost from the store.
    func arrangeMosaic(_ choices: [MosaicChoice], remembering: Bool = true) {
        // Shaped by the choices being asked for, not those on screen: a restore runs before the new choices are stored and would shape its canvas from the fallback aspect.
        guard let layout = MosaicGrid.layout(
            choices: choices,
            viewport: mosaicViewport,
            tileAspect: activeSession?.tileAspect(for: choices) ?? MosaicGrid.windowAspect
        ) else {
            return
        }
        // Anything held down is let go first: the picture is about to take no input, and nothing could release a modifier latched before.
        releaseLatchedModifiers()
        mosaicChoices = choices
        // Remembered as the choices, not the rectangles sent: the windows survive a restart and a rotation.
        if remembering, let hostID = currentHostID {
            MosaicArrangementStore.save(choices, hostID: hostID)
        }
        selectSource(.mosaic(layout))
    }

    /// Asked when the catalogue arrives, the first moment anything knows which windows still exist (a window ID outlives neither a restart nor a quit). Fewer than two survivors is nothing.
    /// A pure lookup: the caller decides instead of the default source.
    func mosaicToRestore(hostID: String?, catalog: CaptureCatalog?) -> [MosaicChoice] {
        guard let hostID else { return [] }
        return MosaicArrangement.restored(
            MosaicArrangementStore.load(hostID: hostID),
            into: catalog
        )
    }

    /// The arrangement wins where both are remembered; with neither, the first display.
    func sourceToRestore(hostID: String?, catalog: CaptureCatalog?) -> CaptureSource? {
        guard let hostID else { return nil }
        return ChosenSource.restored(ChosenSourceStore.load(hostID: hostID), into: catalog)
    }

    /// Sent with the hello so the Mac starts on it rather than on its default display and jumps when the first catalogue arrives. A display only: a window or app may be gone, and a stale display id is corrected by ``sourceToRestore(hostID:catalog:)`` once the catalogue is known.
    func rememberedDisplay(hostID: String?) -> CaptureSource? {
        guard let hostID, case .display? = ChosenSourceStore.load(hostID: hostID) else { return nil }
        return ChosenSourceStore.load(hostID: hostID)
    }

    /// A weight, not a size: it survives a seventh window being added.
    func stepMosaicTileSize(at index: Int, by step: Int) {
        Analytics.featureUsed(.mosaicTileResized)
        guard mosaicChoices.indices.contains(index) else { return }
        let current = mosaicChoices[index].weight
        let next = min(max(current + step, MosaicChoice.minimumWeight), MosaicChoice.maximumWeight)
        guard next != current else { return }

        var choices = mosaicChoices
        choices[index].weight = next
        arrangeMosaic(choices)
    }

    /// A window rather than a slot: a reorder makes the Mac's answer describe the arrangement just left, so resolving an index here would open the wrong window.
    func focusMosaicTile(_ source: CaptureSource) {
        selectSource(source)
    }

    var mosaicChoicesList: [MosaicChoice] { mosaicChoices }

    func moveMosaicTile(from source: Int, to destination: Int) {
        guard mosaicChoices.indices.contains(source),
              mosaicChoices.indices.contains(destination),
              source != destination
        else { return }
        var choices = mosaicChoices
        let moved = choices.remove(at: source)
        choices.insert(moved, at: destination)
        arrangeMosaic(choices)
    }

    func removeMosaicTile(at index: Int) {
        Analytics.featureUsed(.mosaicTileRemoved)
        guard mosaicChoices.indices.contains(index) else { return }
        var choices = mosaicChoices
        choices.remove(at: index)

        // A mosaic of one is not a mosaic: show that window on its own as an ordinary source switch.
        guard choices.count > 1 else {
            // The arrangement goes too: `selectSource(_:)` drops one only for a source that is not a tile, and this is one, so without it the Mac shows the window while this end still describes a mosaic.
            if let hostID = currentHostID {
                MosaicArrangementStore.save([], hostID: hostID)
            }
            mosaicChoices = []
            if let only = choices.first { selectSource(only.source) }
            return
        }
        arrangeMosaic(choices)
    }

    /// The rotation changes a layout's identifier while the Mac's capture keeps the old one, which this end reads as "not showing a mosaic" and the borders vanish.
    /// Asked once the phone has stopped moving: asking at the start puts a different canvas and a decoder flush before the first frame, inside the system's rotation animation. Also a debounce.
    /// Nothing happens unless an arrangement is what the user asked for.
    func refreshMosaicForViewport() {
        mosaicViewportTask?.cancel()
        mosaicViewportTask = Task { @MainActor [weak self] in
            // A settle, not a wait for a measurement: a fifth of a second plus the Mac's hundred milliseconds ends the picture's movement with the screen's.
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled, let self else { return }
            guard activeSession?.isAskingForMosaic == true, !mosaicChoicesList.isEmpty else { return }
            arrangeMosaic(mosaicChoicesList)
        }
    }

    private var mosaicViewportTask: Task<Void, Never>? {
        get { activeSession?.mosaicViewportTask }
        set { activeSession?.mosaicViewportTask = newValue }
    }

    private var mosaicGapTask: Task<Void, Never>? {
        get { activeSession?.mosaicGapTask }
        set { activeSession?.mosaicGapTask = newValue }
    }

    var sourcesThatOpenedNothing: Set<String> {
        get { activeSession?.sourcesThatOpenedNothing ?? [] }
        set { activeSession?.sourcesThatOpenedNothing = newValue }
    }

    var tileOpeningWatch: Task<Void, Never>? {
        get { activeSession?.tileOpeningWatch }
        set { activeSession?.tileOpeningWatch = newValue }
    }

    /// A catalogue is rebuilt from a fresh enumeration each time, so a window can be missing from one and back in the next; thinning on the first would lose the tile and re-ask for a smaller canvas.
    func scheduleMosaicGapCheck() {
        mosaicGapTask?.cancel()
        mosaicGapTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, let self else { return }
            self.dropClosedMosaicTiles()
        }
    }

    /// Thinned rather than discarded, so order and sizes survive.
    /// Re-asked only when the arrangement is showing; one thinned while a tile is open is kept for the way back. Fewer than two survivors is no arrangement.
    func dropClosedMosaicTiles() {
        guard !mosaicChoices.isEmpty, let catalog = activeSession?.catalog else { return }

        let living = mosaicChoices.filter { catalog.descriptor(for: $0.source) != nil }
        // Nothing is thrown away: a catalogue can miss a window for reasons unrelated to the window, so the arrangement waits for it to come back.
        guard living.count > 1, living.count != mosaicChoices.count else { return }

        if isShowingMosaic || isAskingForMosaic {
            arrangeMosaic(living)
        } else {
            mosaicChoices = living
        }
    }

    func returnToMosaic() {
        guard let layout = mosaicLayout else { return }
        // Nothing in an arrangement takes typing: the host refuses input while a mosaic is up.
        showKeyboard = false
        selectSource(.mosaic(layout))
    }
}
