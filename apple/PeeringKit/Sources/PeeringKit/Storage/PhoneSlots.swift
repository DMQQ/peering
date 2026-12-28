import Foundation

/// The phone's stores that are one plain value under one key, with no type of their own to hold the slot.
///
/// The keys and forms are the ones installed phones already hold. Changing one loses that value on every phone.
public enum PhoneSlots {
    /// The element is the app's own: its `Macro` is not this package's.
    public static func customMacros<Macro: Codable>(of _: Macro.Type, in defaults: UserDefaults = .standard) -> DefaultsSlot<[Macro]> {
        DefaultsSlot(key: PreferenceKeys.customMacros, defaults: defaults)
    }

    /// Each Mac's hardware addresses for Wake-on-LAN, by host ID.
    public static func hostMACAddresses(in defaults: UserDefaults = .standard) -> DefaultsSlot<[String: [String]]> {
        DefaultsSlot(key: "hostMACAddresses", defaults: defaults)
    }

    public static func hostLastConnectedAt(in defaults: UserDefaults = .standard) -> DefaultsSlot<[String: Date]> {
        DefaultsSlot(key: "hostLastConnectedAt", defaults: defaults)
    }

    public static func relayRemainingReport(in defaults: UserDefaults = .standard) -> DefaultsSlot<RelayRemainingReport> {
        DefaultsSlot(key: PreferenceKeys.relayRemainingReport, defaults: defaults)
    }

    /// The names the user gave their Macs, by host ID.
    public static func customHostNames(in defaults: UserDefaults = .standard) -> DefaultsSlot<[String: String]> {
        DefaultsSlot(key: "Peering.customHostNames", defaults: defaults, storedAs: .propertyList)
    }

    /// Chat IDs as UUID strings, in the order the tab grid was left in.
    public static func agentTabOrder(in defaults: UserDefaults = .standard) -> DefaultsSlot<[String]> {
        DefaultsSlot(key: "agentTabOrder", defaults: defaults, storedAs: .propertyList)
    }
}
