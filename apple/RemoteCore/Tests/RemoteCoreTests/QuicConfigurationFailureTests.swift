import Foundation
import Testing

@testable import RemoteCore

@Suite("What QUIC tells the person when this device's key cannot be used")
struct QuicConfigurationFailureTests {
    @Test("each failure has words for the person, naming the key")
    func failuresDescribeThemselves() {
        #expect(QuicConfiguration.Failure.privateKeyUnavailable.errorDescription == "This device's key could not be read from the keychain.")
        #expect(QuicConfiguration.Failure.rejected.errorDescription == "This device's key or certificate could not be used for QUIC.")
    }
}
