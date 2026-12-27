import Observation

/// An app tapped outside the dock that has more than one window, waiting for the screen to ask which.
@MainActor @Observable
final class WindowPickerRequests {
    static let shared = WindowPickerRequests()
    var bundleIdentifier: String?
}
