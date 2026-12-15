import Citadel
import Foundation
import NIOCore
import Testing

@testable import SSHCore

@Suite("Why a connection gave no shell")
struct SSHFailureKindTests {
    @Test("a refused, unreachable or silent port is told apart by its errno")
    func socketErrors() {
        #expect(SSHFailureKind.of(IOError(errnoCode: ECONNREFUSED, reason: "connect")) == .refused)
        #expect(SSHFailureKind.of(IOError(errnoCode: EHOSTUNREACH, reason: "connect")) == .unreachable)
        #expect(SSHFailureKind.of(IOError(errnoCode: ENETUNREACH, reason: "connect")) == .unreachable)
        #expect(SSHFailureKind.of(IOError(errnoCode: ETIMEDOUT, reason: "connect")) == .timedOut)
        #expect(SSHFailureKind.of(IOError(errnoCode: EPIPE, reason: "write")) == .other)
    }

    @Test("the dial's own timeout reads as a timeout")
    func connectTimeout() {
        #expect(SSHFailureKind.of(ChannelError.connectTimeout(.seconds(15))) == .timedOut)
    }

    @Test("a turned-down sign-in reads as rejected, not as a network fault")
    func signIn() {
        #expect(SSHFailureKind.of(SSHClientError.allAuthenticationOptionsFailed) == .signInRejected)
        #expect(SSHFailureKind.of(SSHClientError.channelCreationFailed) == .other)
    }

    @Test("a lookup that found nothing to dial is a name not found")
    func nameNotFound() {
        #expect(SSHFailureKind.of(dnsFailed: true, attempts: []) == .nameNotFound)
        #expect(SSHFailureKind.of(dnsFailed: false, attempts: []) == .other)
    }

    @Test("an address that was dialled outranks a lookup that half failed")
    func attemptOutranksLookup() {
        let refused = IOError(errnoCode: ECONNREFUSED, reason: "connect")
        #expect(SSHFailureKind.of(dnsFailed: true, attempts: [refused]) == .refused)
        let unknown = IOError(errnoCode: EPIPE, reason: "connect")
        #expect(SSHFailureKind.of(dnsFailed: false, attempts: [unknown, refused]) == .refused)
    }

    @Test("the session's own errors keep their kind")
    func sessionErrors() {
        let prompt = SSHHostKeyPrompt(endpoint: SSHEndpoint(hostname: "box", port: 22), algorithm: "ssh-ed25519", fingerprint: "SHA256:x")
        #expect(SSHFailureKind.of(SSHSessionError.hostKeyRejected(prompt)) == .hostKeyRejected)
        #expect(SSHFailureKind.of(SSHSessionError.connectFailed(.refused, "refused")) == .refused)
        #expect(SSHFailureKind.of(SSHSessionError.transport("key")) == .other)
    }

    @Test("a changed key offers forgetting it first and never a plain retry")
    func changedKeyRecovery() {
        let offered = SSHFailureKind.hostKeyChanged.recoveries(signsInWithKey: false)
        #expect(offered.first == .forgetKey)
        #expect(!offered.contains(.retry))
    }

    @Test("a turned-down password asks for it again, a turned-down key retries as it is")
    func signInRecovery() {
        #expect(SSHFailureKind.signInRejected.recoveries(signsInWithKey: false).first == .askPassword)
        #expect(SSHFailureKind.signInRejected.recoveries(signsInWithKey: true).first == .retry)
    }

    @Test("a name not found leads with editing, since retrying a typo changes nothing")
    func nameRecovery() {
        #expect(SSHFailureKind.nameNotFound.recoveries(signsInWithKey: false) == [.edit, .retry])
    }

    @Test("every kind offers a way to edit the server")
    func everyKindCanEdit() {
        let kinds: [SSHFailureKind] = [.nameNotFound, .refused, .unreachable, .timedOut, .signInRejected, .hostKeyChanged, .hostKeyRejected, .other]
        for kind in kinds {
            #expect(kind.recoveries(signsInWithKey: false).contains(.edit))
        }
    }
}
