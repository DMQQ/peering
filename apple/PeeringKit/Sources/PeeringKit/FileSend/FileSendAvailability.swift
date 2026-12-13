/// Whether the Mac can send a file to a phone right now, decided once so the drop target, the menu and the Services entry agree.
public enum FileSendAvailability: Equatable, Sendable {
    case noPhone
    /// Connected, but a build from before file offers: it would fail on a message it does not know.
    case phoneNeedsUpdate(phoneName: String)
    case ready(phoneName: String)

    /// The phone using the Mac, as the host knows it. One at a time (see ``SingleDevicePolicy``), so there is no choosing.
    public struct Phone: Equatable, Sendable {
        public var name: String
        public var acceptsFileOffers: Bool

        public init(name: String, acceptsFileOffers: Bool) {
            self.name = name
            self.acceptsFileOffers = acceptsFileOffers
        }
    }

    public init(phone: Phone?) {
        guard let phone else {
            self = .noPhone
            return
        }
        self = phone.acceptsFileOffers ? .ready(phoneName: phone.name) : .phoneNeedsUpdate(phoneName: phone.name)
    }

    public var canSend: Bool {
        if case .ready = self { true } else { false }
    }
}
