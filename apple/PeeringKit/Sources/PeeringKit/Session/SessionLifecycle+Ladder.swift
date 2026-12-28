import Foundation
import RemoteCore

/// The wait between attempts: arming it, cutting it short, and giving up.
extension SessionLifecycle {
    /// Counts the rung it arms. Only called with no wait running.
    mutating func armNextRung(_ run: Run, at now: Moment) -> [Effect] {
        var run = run
        if run.hasBeenReady, run.since == nil { run.since = now.instant }
        // A dial the comeback watch made is one question, whether the Mac is back, and its failure is the answer: it does not start the ladder over.
        guard run.comebackSince == nil,
              let delay = ladder.delay(afterAttempts: run.attempt, hasBeenReady: run.hasBeenReady),
              !hasWindowPassed(for: run, isAwaitingCode: false, at: now)
        else { return giveUp(on: run, at: now) }
        run.attempt += 1
        let (seconds, attoseconds) = delay.components
        state = .waiting(.armed(until: now.date.addingTimeInterval(Double(seconds) + Double(attoseconds) / 1e18)), run)
        return [.scheduleRedial(after: delay)]
    }

    /// One end for both ways a ladder finishes: out of rungs, or out of time. Only called with no wait running.
    private mutating func giveUp(on run: Run, at now: Moment) -> [Effect] {
        var effects: [Effect] = []
        // A restoration that never got its answer ends like one that failed, so the next launch does not open on this Mac again.
        if !run.hasBeenReady, !run.dial.intent.isByPerson { effects.append(.setRestoresAtLaunch(false)) }
        state = .gaveUp(GaveUp(
            at: run.comebackSince ?? now.instant, hasBeenReady: run.hasBeenReady, attempt: run.attempt, isWatchingForMac: run.hasBeenReady
        ))
        // A Mac restarting can take longer than any ladder, so one that had been ready is still dialled once in a while.
        if run.hasBeenReady { effects.append(.scheduleRedial(after: ladder.comebackPollInterval)) }
        return effects
    }

    func cancellingTimer() -> [Effect] {
        switch state {
        case .waiting(.armed, _): [.cancelRedial]
        case .gaveUp(let gaveUp) where gaveUp.isWatchingForMac: [.cancelRedial]
        default: []
        }
    }

    private func hasWindowPassed(for run: Run, isAwaitingCode: Bool, at now: Moment) -> Bool {
        ReconnectWindow.hasPassed(since: run.since, now: now.instant, window: ladder.window, isAwaitingCode: isAwaitingCode)
    }

    private mutating func comebackDial(_ gaveUp: GaveUp, at now: Moment) -> Effect {
        startDial(.resume, hasBeenReady: gaveUp.hasBeenReady, attempt: gaveUp.attempt, comebackSince: gaveUp.at, at: now)
    }

    mutating func timerFired(pictureInPictureIsActive: Bool, at now: Moment) -> [Effect] {
        let mayDial = BackgroundRedial.mayDialFromTimer(appIsBackground: isAppInBackground, pictureInPictureIsActive: pictureInPictureIsActive)
        switch state {
        case .waiting(.armed, let run):
            guard mayDial else {
                state = .waiting(.held, run)
                return []
            }
            return [redial(.resume, continuing: run, at: now)]
        case .gaveUp(var gaveUp) where gaveUp.isWatchingForMac:
            guard ladder.isWithinComebackWindow(since: gaveUp.at, now: now.instant) else {
                gaveUp.isWatchingForMac = false
                state = .gaveUp(gaveUp)
                return []
            }
            guard mayDial else { return [.scheduleRedial(after: ladder.comebackPollInterval)] }
            return [comebackDial(gaveUp, at: now)]
        default:
            return []
        }
    }

    mutating func appReturned(canDialNow: Bool, at now: Moment) -> [Effect] {
        isAppInBackground = false
        switch state {
        case .waiting(let wait, var run):
            // The window measures trying, and nothing is dialled while the app is away: a session put away for ten minutes was otherwise given up on the moment it came back.
            if run.since != nil { run.since = now.instant }
            run.metAppReturn = true
            guard canDialNow || wait == .held else {
                state = .waiting(wait, run)
                return []
            }
            return cancellingTimer() + [redial(.returnFromBackground, continuing: run, at: now)]
        case .dialling(let progress, var run):
            if run.since != nil { run.since = now.instant }
            run.metAppReturn = true
            state = .dialling(progress, run)
            return []
        case .gaveUp(let gaveUp) where gaveUp.hasBeenReady && canDialNow:
            return cancellingTimer() + [startDial(.returnFromBackground, hasBeenReady: true, attempt: gaveUp.attempt, at: now)]
        default:
            return []
        }
    }

    /// The rung this wait belongs to is already counted, so dialling early costs a rung and not the ladder.
    mutating func dialEarly(at now: Moment) -> [Effect] {
        switch state {
        case .waiting(_, let run):
            return cancellingTimer() + [redial(.resume, continuing: run, at: now)]
        case .gaveUp(let gaveUp) where ladder.isWithinComebackWindow(since: gaveUp.at, now: now.instant):
            return cancellingTimer() + [comebackDial(gaveUp, at: now)]
        default:
            return []
        }
    }

    /// A dial already in flight is left to finish.
    mutating func retry(at now: Moment) -> [Effect] {
        switch state {
        case .waiting(_, let run):
            return cancellingTimer() + [redial(.resume, continuing: run, at: now)]
        case .gaveUp(let gaveUp):
            return cancellingTimer() + [startDial(.resume, hasBeenReady: gaveUp.hasBeenReady, attempt: gaveUp.attempt, at: now)]
        default:
            return []
        }
    }

    mutating func checkWindow(at now: Moment) -> [Effect] {
        switch state {
        case .dialling(let progress, let run) where hasWindowPassed(for: run, isAwaitingCode: progress == .confirming, at: now):
            return [.closeDial] + giveUp(on: run, at: now)
        case .waiting(_, let run) where hasWindowPassed(for: run, isAwaitingCode: false, at: now):
            return cancellingTimer() + giveUp(on: run, at: now)
        default:
            return []
        }
    }
}
