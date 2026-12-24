import Foundation
import RemoteCore

/// The dock's app pages, kept until what they are made from changes: sorting every app on each animation frame stuttered the sheets.
@MainActor
enum DockAppSheetCache {
    struct Key: Equatable {
        /// Cheap while unchanged: arrays sharing one buffer compare without walking it.
        let catalog: CaptureCatalog?
        let layout: String
        let usage: [String: Int]
        let columns: Int
    }

    private static var last: (key: Key, sheets: [DockSheet])?

    static func sheets(for key: Key, make: () -> [DockSheet]) -> [DockSheet] {
        if let last, last.key == key { return last.sheets }
        let sheets = make()
        last = (key, sheets)
        return sheets
    }
}
