import Foundation
import Network
import RemoteCore
import Security

extension PeerConnection {
    var peerPublicKey: Data? {
        if let quic { return quic.peerPublicKey }
        guard let metadata = connection?.metadata(definition: NWProtocolTLS.definition)
                as? NWProtocolTLS.Metadata
        else { return nil }

        let collector = CertificateCollector()
        sec_protocol_metadata_access_peer_certificate_chain(metadata.securityProtocolMetadata) { certificate in
            collector.append(sec_certificate_copy_ref(certificate).takeRetainedValue())
        }
        return collector.leaf.flatMap { SPKI.bytes(of: $0) }
    }

    /// For the diagnostics panel: anything but "TLS 1.3" means version pinning did not take effect.
    var negotiatedTLSVersion: String {
        if quic != nil { return "QUIC (TLS 1.3)" }
        guard let metadata = connection?.metadata(definition: NWProtocolTLS.definition)
                as? NWProtocolTLS.Metadata
        else { return "None" }

        let version = sec_protocol_metadata_get_negotiated_tls_protocol_version(
            metadata.securityProtocolMetadata
        )
        switch version {
        case .TLSv13: return "TLS 1.3"
        case .TLSv12: return "TLS 1.2"
        default: return "unknown"
        }
    }
}

/// Accumulates certificates from `sec_protocol_metadata_access_peer_certificate_chain`.
private final class CertificateCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var certificates: [SecCertificate] = []

    func append(_ certificate: SecCertificate) {
        lock.withLock { certificates.append(certificate) }
    }

    var leaf: SecCertificate? {
        lock.withLock { certificates.first }
    }
}
