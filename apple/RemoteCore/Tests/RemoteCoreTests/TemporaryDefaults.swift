import Foundation
import os

/// Fresh `UserDefaults` suites for one test, gone with their folder when this is released or `remove()` is called.
/// Suites are named by a path: one named by a word leaves an empty file in ~/Library/Preferences after it is removed.
final class TemporaryDefaults: Sendable {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent("TemporaryDefaults-" + UUID().uuidString)
    private let suites = OSAllocatedUnfairLock(initialState: [String]())

    deinit {
        remove()
    }

    func make() -> UserDefaults {
        let suite = folder.appendingPathComponent(UUID().uuidString).path
        // Never `.standard` as a fallback: a test would then write to the real defaults.
        guard let defaults = UserDefaults(suiteName: suite) else {
            preconditionFailure("A suite named by a path is neither the global domain nor the app's own, so it always opens.")
        }
        suites.withLock { $0.append(suite) }
        return defaults
    }

    func remove() {
        for suite in suites.withLock({ $0 }) {
            UserDefaults.standard.removePersistentDomain(forName: suite)
        }
        // Nothing to report: the folder only exists once a suite has written to it.
        try? FileManager.default.removeItem(at: folder)
    }
}
