import Foundation

/// What a session's mover has learnt about each address of its peer, and whether one has earned a move onto it.
///
/// Why it exists: the mover used to move onto any better kind of path the moment one answer came back. On 2026-12-27 one connection went tailnet, relay, tailnet, forward inside two seconds, each time onto a path that had just gone silent or had answered once, and the session was redialled twice.
struct PathStanding: Sendable, Equatable {
    /// Why an address is not moved onto yet.
    enum Blocker: Sendable, Equatable {
        /// It went silent under this session and is resting.
        case resting
        /// A silence has just moved the session, or this address has failed it before, and it has not kept answering for long enough since.
        case unproven
        /// The connection moved onto a direct path a moment ago.
        case settling
        case unanswered
        /// Its answers take clearly longer than the path in use.
        case slower
    }

    /// After a silence moved the session to the relay, only an address that has proven itself is moved onto: the network that dropped one path is usually still changing.
    static let holdDown: Duration = .seconds(10)
    /// Proven is every question answered for this long: at four questions a second, twelve answers in a row.
    static let provenAfter: Duration = .seconds(3)
    /// The rest of a path that went silent under the session, doubled each time it does so again before it is forgiven.
    static let firstRest: Duration = .seconds(10)
    static let longestRest: Duration = .seconds(240)
    /// After its rest a path stays on record this long: it has to prove itself to be moved onto, and going silent again doubles its rest.
    static let probation: Duration = .seconds(120)
    /// Between two moves onto better direct paths, so a session does not climb the ranks one path at a time. The LAN is exempt: arriving home is the one move worth making at once.
    static let upgradeSpacing: Duration = .seconds(10)
    /// A question this old without an answer was lost, or answered too late to count.
    static let answerPatience: Duration = .seconds(1)
    private static let roundTripsKept = 5

    private struct Answers: Sendable, Equatable {
        var openQuestions: [ContinuousClock.Instant] = []
        var roundTrips: [Duration] = []
        var hasAnswered = false
        var unbrokenSince: ContinuousClock.Instant?

        func hasLostAQuestion(_ now: ContinuousClock.Instant) -> Bool {
            openQuestions.first.map { now - $0 > PathStanding.answerPatience } ?? false
        }

        mutating func endRunIfBroken(_ now: ContinuousClock.Instant) {
            guard hasLostAQuestion(now) else { return }
            unbrokenSince = nil
            roundTrips = []
            openQuestions.removeAll { now - $0 > PathStanding.answerPatience }
        }

        func hasKeptAnswering(_ now: ContinuousClock.Instant) -> Bool {
            guard !hasLostAQuestion(now), let unbrokenSince else { return false }
            return now - unbrokenSince >= PathStanding.provenAfter
        }

        var typicalRoundTrip: Duration? {
            let sorted = roundTrips.sorted()
            return sorted.isEmpty ? nil : sorted[sorted.count / 2]
        }
    }

    private struct Rest: Sendable, Equatable {
        var times: Int
        var until: ContinuousClock.Instant
        /// Past this the address starts again with a clean record.
        var forgivenAt: ContinuousClock.Instant
    }

    private var answers: [QuicAddress: Answers] = [:]
    private var rests: [QuicAddress: Rest] = [:]
    private var holdDownUntil: ContinuousClock.Instant?
    private var upgradedAt: ContinuousClock.Instant?

    mutating func asked(_ address: QuicAddress, now: ContinuousClock.Instant) {
        answers[address, default: Answers()].endRunIfBroken(now)
        answers[address]?.openQuestions.append(now)
    }

    /// An answer came back from `address`. Which question it answers is not known here, so it closes the oldest: a lost one then shows a question later.
    mutating func answered(_ address: QuicAddress, roundTrip: Duration?, now: ContinuousClock.Instant) {
        var record = answers[address] ?? Answers()
        record.endRunIfBroken(now)
        if !record.openQuestions.isEmpty { record.openQuestions.removeFirst() }
        record.hasAnswered = true
        if record.unbrokenSince == nil { record.unbrokenSince = now }
        if let roundTrip { record.roundTrips = Array((record.roundTrips + [roundTrip]).suffix(Self.roundTripsKept)) }
        answers[address] = record
    }

    /// The path in use went silent and the session fell back to the relay. `address` is that path when it is known.
    mutating func wentSilent(_ address: QuicAddress?, now: ContinuousClock.Instant) {
        holdDownUntil = now + Self.holdDown
        guard let address else { return }
        let times = (record(of: address, now)?.times ?? 0) + 1
        let rest = min(Self.longestRest, Self.firstRest * (1 << min(times - 1, 8)))
        rests[address] = Rest(times: times, until: now + rest, forgivenAt: now + rest + Self.probation)
        answers[address] = nil
    }

    mutating func movedOntoDirectPath(now: ContinuousClock.Instant) {
        upgradedAt = now
    }

    /// What `address` has answered no longer says anything: it failed validation, or was left.
    mutating func forget(_ address: QuicAddress) {
        answers[address] = nil
    }

    /// Answers belong to the network they were heard on. Rests and the hold-down stay: iOS reports several changes in one walk out of Wi-Fi range, which is when a path that just went silent answers once more.
    mutating func networkChanged() {
        answers = [:]
        upgradedAt = nil
    }

    /// Why `address` is not worth asking quiche to validate, or nil when it is. `inUse` is the round trip of the path the connection is on.
    func blocker(for address: QuicAddress, kind: PathKind, inUse: Duration?, now: ContinuousClock.Instant) -> Blocker? {
        if let restriction = restriction(on: address, kind: kind, now: now) { return restriction }
        guard let record = answers[address], record.hasAnswered else { return .unanswered }
        if let inUse, let typical = record.typicalRoundTrip, Self.isClearlySlower(typical, than: inUse) { return .slower }
        return nil
    }

    /// What keeps the connection off `address` whatever it has answered, which also holds for a path quiche has already validated.
    func restriction(on address: QuicAddress, kind: PathKind, now: ContinuousClock.Instant) -> Blocker? {
        let rest = record(of: address, now)
        if let rest, now < rest.until { return .resting }
        let isHeldDown = holdDownUntil.map { now < $0 } ?? false
        if rest != nil || isHeldDown, !(answers[address]?.hasKeptAnswering(now) ?? false) { return .unproven }
        if kind != .lan, let upgradedAt, now - upgradedAt < Self.upgradeSpacing { return .settling }
        return nil
    }

    /// Half as long again and 50 ms: an idle question against a path carrying a picture is not like for like, so only a clear gap counts.
    static func isClearlySlower(_ candidate: Duration, than inUse: Duration) -> Bool {
        candidate > inUse * 3 / 2 + .milliseconds(50)
    }

    private func record(of address: QuicAddress, _ now: ContinuousClock.Instant) -> Rest? {
        rests[address].flatMap { now < $0.forgivenAt ? $0 : nil }
    }
}
