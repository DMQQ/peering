import RemoteCore

extension SessionModel {
    private var catalogGapTask: Task<Void, Never>? {
        get { activeSession?.catalogGapTask }
        set { activeSession?.catalogGapTask = newValue }
    }

    /// A catalogue is rebuilt from a fresh enumeration each time, so a window can be missing from one and back in the next; acting on the first would lose a mosaic tile or leave a window that is still open.
    /// Not restarted by each catalogue: a steady stream of them would hold it off for good, and it reads the latest one when it runs.
    func scheduleCatalogGapCheck() {
        guard catalogGapTask == nil else { return }
        catalogGapTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, let self else { return }
            self.catalogGapTask = nil
            self.dropClosedMosaicTiles()
            self.leaveLostSource()
        }
    }

    /// A window or app shown on its own that the Mac closed, quit or minimised is left for the first display, as closing it from here does: its last frame otherwise stayed up, as if it were still open.
    private func leaveLostSource() {
        guard let catalog, let activeSourceID, catalog.hasLost(sourceID: activeSourceID),
              let display = catalog.displays.first?.source
        else { return }
        selectSource(display)
    }
}
