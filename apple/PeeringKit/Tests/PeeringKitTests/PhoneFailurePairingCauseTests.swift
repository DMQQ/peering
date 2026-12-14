import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

struct PhoneFailurePairingCauseTests {
    @Test func aRefusedPairingIsTheConfirmStage() {
        let found = PhoneFailure.pairingFailure(reason: .pairingRefused, stage: .pairing)
        #expect(found?.stage == .confirm)
        #expect(found?.reason == .session(.pairingRefused))
    }

    @Test func aPairingThatCouldNotBeSavedIsThePinStoreStage() {
        #expect(PhoneFailure.pairingFailure(reason: .pairingNotSaved, stage: .ready)?.stage == .pinStore)
    }

    @Test func aHandshakeFailureAtThePairingStageIsACommitmentMismatch() {
        let found = PhoneFailure.pairingFailure(reason: .handshake, stage: .pairing)
        #expect(found?.stage == .commit)
        #expect(found?.reason == .codeMismatch)
    }

    @Test func anyOtherFailureAtThePairingStageIsTheCommitStage() {
        let found = PhoneFailure.pairingFailure(reason: .timedOut, stage: .pairing)
        #expect(found?.stage == .commit)
        #expect(found?.reason == .session(.timedOut))
    }

    @Test func aFailureBeforeOrAfterPairingIsNotAPairingFailure() {
        #expect(PhoneFailure.pairingFailure(reason: .timedOut, stage: .tls) == nil)
        #expect(PhoneFailure.pairingFailure(reason: .handshake, stage: .handshake) == nil)
    }

    @Test(arguments: [
        (PhoneFailure.PairingReason.empty, "empty"),
        (.pairingCodeNotAnID, "pairingCodeNotAnID"),
        (.notAPairingCode, "notAPairingCode"),
        (.notAnID, "notAnID"),
        (.codeMismatch, "codeMismatch"),
        (.cancelled, "cancelled"),
        (.session(.pinMismatch), "pinMismatch"),
    ])
    func everyPairingReasonHasAClosedName(reason: PhoneFailure.PairingReason, name: String) {
        #expect(reason.name == name)
    }

    @Test(arguments: [
        (ECANCELED, PhoneFailure.Cause.cancelled), (ETIMEDOUT, .timedOut), (ENETUNREACH, .unreachable), (EHOSTDOWN, .unreachable),
        (ECONNRESET, .hostClosed), (EPIPE, .hostClosed), (EACCES, .denied), (EPERM, .denied), (ENOENT, .notFound),
        (EDQUOT, .diskFull), (EINVAL, .other),
    ])
    func aPOSIXNumberMapsToItsCause(code: Int32, cause: PhoneFailure.Cause) {
        #expect(PhoneFailure.cause(of: NSError(domain: NSPOSIXErrorDomain, code: Int(code))).cause == cause)
    }

    @Test func urlAndCocoaErrorsOutsideTheKnownSetAreOther() {
        #expect(PhoneFailure.cause(of: URLError(.badURL)).cause == .other)
        #expect(PhoneFailure.cause(of: CocoaError(.fileWriteUnknown)).cause == .other)
        #expect(PhoneFailure.cause(of: NSError(domain: "somewhere", code: 7)).cause == .other)
        #expect(PhoneFailure.cause(of: NSError(domain: "somewhere", code: 7)).code == 7)
    }

    @Test func moreURLAndCocoaErrorsMapToTheirCause() {
        #expect(PhoneFailure.cause(of: URLError(.cancelled)).cause == .cancelled)
        #expect(PhoneFailure.cause(of: URLError(.timedOut)).cause == .timedOut)
        #expect(PhoneFailure.cause(of: URLError(.cannotConnectToHost)).cause == .refused)
        #expect(PhoneFailure.cause(of: URLError(.networkConnectionLost)).cause == .hostClosed)
        #expect(PhoneFailure.cause(of: CocoaError(.fileWriteOutOfSpace)).cause == .diskFull)
        #expect(PhoneFailure.cause(of: CocoaError(.fileReadNoPermission)).cause == .denied)
        #expect(PhoneFailure.cause(of: CocoaError(.fileReadCorruptFile)).cause == .unreadable)
    }
}
