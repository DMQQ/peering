import CoreGraphics
import Observation
import Testing
@testable import PeeringKit

@MainActor
struct PictureViewportStoreTests {
    private final class Flag: @unchecked Sendable { var isRaised = false } // Raised and read on the main actor only.

    private func changes(in store: PictureViewportStore, reading read: () -> Void, during change: () -> Void) -> Bool {
        let flag = Flag()
        withObservationTracking(read) { flag.isRaised = true }
        change()
        return flag.isRaised
    }

    @Test func movingAZoomedPictureTellsOnlyThoseWhoFollowItsPosition() {
        let store = PictureViewportStore()
        store.machine.place(PictureViewport(zoom: 2, pan: .zero))
        let move = { store.machine.place(PictureViewport(zoom: 2.4, pan: CGSize(width: 30, height: 10))) }

        #expect(!changes(in: store, reading: { _ = (store.scene, store.isZoomedIn, store.isEnlarged, store.caretIsReleased) }, during: move))
        store.machine.place(PictureViewport(zoom: 2, pan: .zero))
        #expect(changes(in: store, reading: { _ = store.machine }, during: move))
    }

    @Test func crossingTheFitIsReportedBothWays() {
        let store = PictureViewportStore()
        let read = { _ = store.isZoomedIn }

        #expect(changes(in: store, reading: read) { store.machine.place(PictureViewport(zoom: 1.5, pan: .zero)) })
        #expect(store.isZoomedIn)
        #expect(changes(in: store, reading: read) { store.machine.place(PictureViewport(zoom: 1, pan: .zero)) })
        #expect(!store.isZoomedIn)
    }

    @Test func aFilledPictureIsEnlargedWithoutBeingZoomedIn() {
        let store = PictureViewportStore()
        var scene = store.scene
        scene.baseScale = 1.6
        store.machine.update(scene)

        #expect(store.scene.baseScale == 1.6)
        #expect(store.isEnlarged)
        #expect(!store.isZoomedIn)
    }
}
