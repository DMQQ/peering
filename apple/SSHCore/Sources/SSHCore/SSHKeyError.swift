import Foundation

/// Every case carries the sentence the editor shows: a public key pasted for a private one, and a passphrase-protected key, are what a generic "invalid key" would send users hunting for.
public enum SSHKeyError: Error, Sendable, Equatable {
    /// Not a private key block at all; the likeliest cause is pasting the public half.
    case notAPrivateKey
    case malformed(String)
    /// Citadel has no ECDSA signing, so a pasted `ecdsa-sha2-nistp256` key has no way in however well-formed.
    case unsupportedAlgorithm(String)
    /// Encrypted with a cipher other than the two Citadel implements, or a bcrypt cost it refuses.
    case unsupportedFormat(String)
    case passphraseNeeded
    case passphraseWrong

    public var message: String {
        switch self {
        case .notAPrivateKey:
            return "That is not a private key. A private key starts with -----BEGIN OPENSSH PRIVATE KEY-----. If you pasted a line starting with ssh-ed25519, that is the public half, which goes on the server rather than here."
        case .malformed(let reason):
            return "This key could not be read: \(reason)"
        case .unsupportedAlgorithm(let name):
            return "This app can sign with ed25519 and RSA keys. A \(name) key cannot be used here, so it is better not to save one and find out at the next connection."
        case .unsupportedFormat(let detail):
            return detail
        case .passphraseNeeded:
            return "This key has a passphrase. Type it so the app can unlock the key when it connects."
        case .passphraseWrong:
            return "That passphrase did not unlock this key."
        }
    }
}
