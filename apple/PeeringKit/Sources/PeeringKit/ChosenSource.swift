import Foundation
import RemoteCore

/// The one source a Mac was last left on, remembered for the next time it is opened.
public enum ChosenSourceStore {
    private static let key = "Peering.chosenSources"

    private static func slot(in defaults: UserDefaults) -> DefaultsSlot<[String: CaptureSource]> {
        DefaultsSlot(key: key, defaults: defaults)
    }

    public static func load(hostID: String, from defaults: UserDefaults = .standard) -> CaptureSource? {
        slot(in: defaults).load().value?[hostID]
    }

    public static func save(_ source: CaptureSource?, hostID: String, to defaults: UserDefaults = .standard) {
        slot(in: defaults).updateOrLog(from: [:]) { $0[hostID] = source }
    }
}

public enum ChosenSource {
    /// The remembered source, if this Mac still has it.
    public static func restored(_ source: CaptureSource?, into catalog: CaptureCatalog?) -> CaptureSource? {
        guard let source, let catalog else { return nil }
        return catalog.descriptor(for: source) == nil ? nil : source
    }
}
