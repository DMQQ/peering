import Foundation
import Security

/// Pins the `SubjectPublicKeyInfo` rather than certificate bytes, so either side can re-mint its certificate without invalidating a pin, with no ASN.1 parsing (for P-256, the 65-byte point `0x04 ‖ X ‖ Y`).
public enum SPKI {
    public static func bytes(of certificate: SecCertificate) -> Data? {
        guard let key = SecCertificateCopyKey(certificate) else { return nil }
        var error: Unmanaged<CFError>?
        guard let raw = SecKeyCopyExternalRepresentation(key, &error) else { return nil }
        return raw as Data
    }

    /// Constant-time: the attacker controls the presented key.
    public static func matches(_ lhs: Data, _ rhs: Data) -> Bool {
        ConstantTime.equals(lhs, rhs)
    }
}
