extension CaptureCatalog {
    /// Whether the window or app shown on its own has left the Mac's list: closed, quit or minimised. A display and an arrangement have their own handling, so they are never lost here.
    public func hasLost(sourceID: String) -> Bool {
        let standsAlone = sourceID.hasPrefix("window:") || sourceID.hasPrefix("application:")
        return standsAlone && !all.contains { $0.id == sourceID }
    }
}
