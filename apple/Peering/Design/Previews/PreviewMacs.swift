#if DEBUG
import Network
import RemoteCore

/// The pretend Macs every preview shows, so the same names and IDs appear on every canvas.
enum PreviewMacs {
    struct Mac {
        let id: String
        let name: String
    }

    static let studio = Mac(id: "preview-mac-studio", name: "Mac Studio")
    static let laptop = Mac(id: "preview-macbook-pro", name: "MacBook Pro")
    static let office = Mac(id: "preview-office-imac", name: "Office iMac")

    /// A Mac as Bonjour lists it on the phone's network.
    static func nearby(_ mac: Mac) -> DiscoveredHost {
        DiscoveredHost(
            id: mac.id,
            name: mac.name,
            endpoint: .service(name: mac.name, type: ProtocolInfo.bonjourServiceType, domain: "local.", interface: nil),
            protocolVersion: ProtocolInfo.version,
            interfaceCount: 1
        )
    }
}
#endif
