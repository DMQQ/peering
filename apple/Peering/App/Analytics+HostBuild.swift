import PeeringKit

/// The one place the Mac's build joins an event: ``send(_:_:)`` and ``failed(_:in:context:)`` both read it, so no event adds the property by hand.
extension Analytics {
    /// Installed once with the model; until then, and with no Mac open, events carry no Mac build.
    static var hostBuildSource: () -> HostBuild? = { nil }

    static func hostBuildProperties() -> [String: String] {
        hostBuildSource()?.analyticsProperties ?? [:]
    }
}
