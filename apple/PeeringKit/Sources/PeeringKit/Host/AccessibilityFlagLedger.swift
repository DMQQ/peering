/// The switches turned on in other apps so that they show their text fields, and which of them have to be turned off again.
///
/// Pure. The caller touches it on one queue.
public struct AccessibilityFlagLedger: Sendable {
    public typealias Instant = ContinuousClock.Instant

    /// Chromium and Electron apps build their accessibility tree only for assistive software, so their text fields are invisible until asked.
    public enum Flag: String, CaseIterable, Sendable {
        /// Electron honours this one, but Chrome answers it with "attribute unsupported".
        case manualAccessibility = "AXManualAccessibility"
        /// What exposes a page's fields in Chrome. Kept to browsers because it slows window animations elsewhere.
        case enhancedUserInterface = "AXEnhancedUserInterface"
    }

    public struct Setting: Sendable, Equatable {
        public let process: Int32
        public let flag: Flag

        public init(process: Int32, flag: Flag) {
            self.process = process
            self.flag = flag
        }
    }

    private struct Entry: Sendable {
        let raised: [Flag]
        var lastUsed: Instant
    }

    /// Not at once when an app loses focus: a browser takes seconds to build its tree again, and a phone switching between two apps would find its fields missing on every return.
    static let linger: Duration = .seconds(300)

    private var entries: [Int32: Entry] = [:]

    public init() {}

    /// The switches to turn on now, none for an app already asked.
    /// - Parameter found: how the app has a switch before it is touched, nil when it will not say, which is taken for off: Electron does not answer for its own.
    public mutating func expose(_ process: Int32, isChromiumBrowser: Bool, at now: Instant, found: (Flag) -> Bool?) -> [Flag] {
        guard entries[process] == nil else {
            entries[process]?.lastUsed = now
            return []
        }
        let wanted: [Flag] = isChromiumBrowser ? Flag.allCases : [.manualAccessibility]
        let raised = wanted.filter { found($0) != true }
        entries[process] = Entry(raised: raised, lastUsed: now)
        return raised
    }

    public mutating func inUse(_ processes: [Int32], at now: Instant) {
        for process in processes { entries[process]?.lastUsed = now }
    }

    /// The switches to turn off in the apps left long ago. Each is answered once.
    public mutating func takeIdle(at now: Instant, screenReaderRuns: @autoclosure () -> Bool) -> [Setting] {
        take(entries.filter { now - $0.value.lastUsed >= Self.linger }.map(\.key), screenReaderRuns: screenReaderRuns)
    }

    public mutating func takeAll(screenReaderRuns: @autoclosure () -> Bool) -> [Setting] {
        take(Array(entries.keys), screenReaderRuns: screenReaderRuns)
    }

    /// With a screen reader running the switches are its own by now, and turned off they would blind it.
    private mutating func take(_ processes: [Int32], screenReaderRuns: () -> Bool) -> [Setting] {
        guard !processes.isEmpty else { return [] }
        let settings = processes.sorted().flatMap { process in
            (entries.removeValue(forKey: process)?.raised ?? []).map { Setting(process: process, flag: $0) }
        }
        return screenReaderRuns() ? [] : settings
    }
}
