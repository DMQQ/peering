import CoreGraphics
import Foundation
import RemoteCore

enum CaptureSourceKindWireSamples: WireSampleSet {
    enum Name: CaseIterable, Sendable {
        case display, application, window
    }

    static let all: [CaptureSourceDescriptor.Kind] = [
        .display,
        .application,
        .window,
    ]

    /// No `default`: a case added to the wire does not compile here until it has a name, and then the samples fail their test until it has a sample and its bytes.
    static func name(of value: CaptureSourceDescriptor.Kind) -> Name {
        switch value {
        case .display: .display
        case .application: .application
        case .window: .window
        }
    }

    static let golden: [Name: String] = [
        .display: #""display""#,
        .application: #""application""#,
        .window: #""window""#,
    ]
}

enum VideoTransportWireSamples: WireSampleSet {
    enum Name: CaseIterable, Sendable {
        case primary, control
    }

    static let all: [VideoTransport] = [
        .primary,
        .control,
    ]

    /// No `default`: a case added to the wire does not compile here until it has a name, and then the samples fail their test until it has a sample and its bytes.
    static func name(of value: VideoTransport) -> Name {
        switch value {
        case .primary: .primary
        case .control: .control
        }
    }

    static let golden: [Name: String] = [
        .primary: #""primary""#,
        .control: #""control""#,
    ]
}

enum VideoCodecWireSamples: WireSampleSet {
    enum Name: CaseIterable, Sendable {
        case h264, hevc
    }

    static let all: [VideoCodec] = [
        .h264,
        .hevc,
    ]

    /// No `default`: a case added to the wire does not compile here until it has a name, and then the samples fail their test until it has a sample and its bytes.
    static func name(of value: VideoCodec) -> Name {
        switch value {
        case .h264: .h264
        case .hevc: .hevc
        }
    }

    static let golden: [Name: String] = [
        .h264: #""h264""#,
        .hevc: #""hevc""#,
    ]
}

enum AudioCodecWireSamples: WireSampleSet {
    enum Name: CaseIterable, Sendable {
        case pcmFloat32
    }

    static let all: [AudioCodec] = [
        .pcmFloat32,
    ]

    /// No `default`: a case added to the wire does not compile here until it has a name, and then the samples fail their test until it has a sample and its bytes.
    static func name(of value: AudioCodec) -> Name {
        switch value {
        case .pcmFloat32: .pcmFloat32
        }
    }

    static let golden: [Name: String] = [
        .pcmFloat32: #""pcmFloat32""#,
    ]
}

enum LiveActivityKindWireSamples: WireSampleSet {
    enum Name: CaseIterable, Sendable {
        case session, agentChat
    }

    static let all: [LiveActivityKind] = [
        .session,
        .agentChat,
    ]

    /// No `default`: a case added to the wire does not compile here until it has a name, and then the samples fail their test until it has a sample and its bytes.
    static func name(of value: LiveActivityKind) -> Name {
        switch value {
        case .session: .session
        case .agentChat: .agentChat
        }
    }

    static let golden: [Name: String] = [
        .session: #""session""#,
        .agentChat: #""agentChat""#,
    ]
}

enum PushEnvironmentWireSamples: WireSampleSet {
    enum Name: CaseIterable, Sendable {
        case production, sandbox
    }

    static let all: [PushEnvironment] = [
        .production,
        .sandbox,
    ]

    /// No `default`: a case added to the wire does not compile here until it has a name, and then the samples fail their test until it has a sample and its bytes.
    static func name(of value: PushEnvironment) -> Name {
        switch value {
        case .production: .production
        case .sandbox: .sandbox
        }
    }

    static let golden: [Name: String] = [
        .production: #""production""#,
        .sandbox: #""sandbox""#,
    ]
}

enum ClipboardKindWireSamples: WireSampleSet {
    enum Name: CaseIterable, Sendable {
        case text, image
    }

    static let all: [ClipboardPayload.Kind] = [
        .text,
        .image,
    ]

    /// No `default`: a case added to the wire does not compile here until it has a name, and then the samples fail their test until it has a sample and its bytes.
    static func name(of value: ClipboardPayload.Kind) -> Name {
        switch value {
        case .text: .text
        case .image: .image
        }
    }

    static let golden: [Name: String] = [
        .text: #""text""#,
        .image: #""image""#,
    ]
}
