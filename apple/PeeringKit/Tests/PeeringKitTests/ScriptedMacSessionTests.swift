import RemoteCoreTestSupport
import Testing

/// Serialized, and the one home in this target for tests that mint identities: two suites minting keys at once make `SecKeyCreateRandomKey` fail with `errSecItemNotFound`. Nested suites inherit the trait, so a new one goes inside this.
@Suite("The phone's session against a scripted Mac", .serialized, .timeLimit(.minutes(1)), .enabled(if: keychainIsUsable))
struct ScriptedMacSessionTests {}
