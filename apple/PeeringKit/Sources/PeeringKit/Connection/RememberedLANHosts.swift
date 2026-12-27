import Foundation
import Network
import RemoteCore

/// Where each Mac was last found on the local network, kept across launches so it can be dialled before Bonjour answers.
public enum RememberedLANHosts {
    private static let key = "Peering.rememberedLANHosts"

    private struct Stored: Codable {
        var name: String
        var serviceName: String?
        var serviceType: String?
        var serviceDomain: String?
        var host: String?
        var port: UInt16?
        var protocolVersion: UInt16?
        var interfaceCount: Int

        /// Nil for an endpoint that is neither a Bonjour service nor an address, which cannot be written down.
        init?(_ host: DiscoveredHost) {
            name = host.name
            protocolVersion = host.protocolVersion
            interfaceCount = host.interfaceCount
            switch host.endpoint {
            case .service(let name, let type, let domain, _):
                serviceName = name
                serviceType = type
                serviceDomain = domain
            case .hostPort(let address, let port):
                self.host = "\(address)"
                self.port = port.rawValue
            default:
                return nil
            }
        }

        var endpoint: NWEndpoint? {
            if let serviceName, let serviceType {
                return .service(name: serviceName, type: serviceType, domain: serviceDomain ?? "local.", interface: nil)
            }
            if let host, let port = port.flatMap(NWEndpoint.Port.init(rawValue:)) {
                return .hostPort(host: NWEndpoint.Host(host), port: port)
            }
            return nil
        }
    }

    private static func slot(in defaults: UserDefaults) -> DefaultsSlot<[String: Stored]> {
        DefaultsSlot(key: key, defaults: defaults)
    }

    public static func load(from defaults: UserDefaults = .standard) -> [String: DiscoveredHost] {
        var hosts: [String: DiscoveredHost] = [:]
        for (id, entry) in slot(in: defaults).load().value ?? [:] {
            guard let endpoint = entry.endpoint else { continue }
            hosts[id] = DiscoveredHost(
                id: id,
                name: entry.name,
                endpoint: endpoint,
                protocolVersion: entry.protocolVersion,
                interfaceCount: entry.interfaceCount
            )
        }
        return hosts
    }

    public static func save(_ hosts: [String: DiscoveredHost], to defaults: UserDefaults = .standard) {
        slot(in: defaults).saveOrLog(hosts.compactMapValues(Stored.init))
    }
}
