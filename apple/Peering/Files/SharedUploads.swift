import Foundation
import Observation

/// Files the share extension staged, waiting for a Mac to be connected and a folder to be chosen. See ``SendToMacSheet``.
@MainActor @Observable
final class SharedUploads {
    static let shared = SharedUploads()

    var files: [URL] = []
}
