import Foundation

/// What this phone keeps about one Mac in its own defaults, taken away together when the person forgets that Mac.
/// Kept elsewhere, and erased by the app: the pin and the saved password (Keychain), the wallpaper, and the lists ``SessionModel`` holds in memory.
public enum MacRecords {
    /// The Macs this phone still keeps something about though they are no longer paired: forgotten by a build that left it behind, or while the app was closed.
    /// - Parameter paired: nil when the pins could not be read, which says nothing about who is paired.
    /// - Parameter inUse: Macs with a session open, one being paired right now among them.
    public static func leftBehind(known: Set<String>, paired: Set<String>?, inUse: Set<String>) -> Set<String> {
        guard let paired else { return [] }
        return known.subtracting(paired).subtracting(inUse)
    }

    /// - Parameter names: every name the Mac is known by here. Folders are kept under a name.
    /// - Parameter sharedNames: names another paired Mac also goes by, whose folders stay.
    public static func erase(hostID: String, names: Set<String>, sharedNames: Set<String> = [], from defaults: UserDefaults = .standard) {
        ChosenSourceStore.save(nil, hostID: hostID, to: defaults)
        MosaicArrangementStore.save([], hostID: hostID, to: defaults)
        ApplicationFavourites(hostID: hostID, defaults: defaults).clear()
        ApplicationUsage(hostID: hostID, defaults: defaults).clear()
        DockLayout.forgetPins(host: hostID, in: defaults)
        SessionModeMemory(defaults: defaults).forget(hostID)
        HostPlatformMemory(defaults: defaults).forget(hostID)
        var pictures = HostPictures(defaults: defaults)
        pictures.forget(hostID)
        ReportedMacSettings(defaults: defaults).forget(hostID)
        RememberedAddressBook.tailnet(in: defaults).store([], for: hostID)
        RememberedAddressBook.hotspot(in: defaults).store([], for: hostID)
        AgentChatNames(defaults: defaults, hostKey: hostID).forgetAll()
        AgentGuardStore(defaults: defaults, hostKey: hostID).forgetCaps()
        LastActivity.clear(hostID: hostID, from: defaults)
        LastMacStore(defaults: defaults).forget(hostID)
        FolderMemory(defaults: defaults).forget(forHostID: hostID)
        for name in names.subtracting(sharedNames) {
            // Earlier builds kept the Files folder under the name.
            FolderMemory(defaults: defaults).forget(forHostID: name)
            AgentFolderHistory.forget(macName: name, in: defaults)
        }
    }
}
