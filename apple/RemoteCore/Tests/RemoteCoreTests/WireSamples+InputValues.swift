import CoreGraphics
import Foundation
import RemoteCore

enum MouseButtonWireSamples: WireSampleSet {
    enum Name: CaseIterable, Sendable {
        case left, right, middle
    }

    static let all: [MouseButton] = [
        .left,
        .right,
        .middle,
    ]

    /// No `default`: a case added to the wire does not compile here until it has a name, and then the samples fail their test until it has a sample and its bytes.
    static func name(of value: MouseButton) -> Name {
        switch value {
        case .left: .left
        case .right: .right
        case .middle: .middle
        }
    }

    static let golden: [Name: String] = [
        .left: #"0"#,
        .right: #"1"#,
        .middle: #"2"#,
    ]
}

enum WindowActionWireSamples: WireSampleSet {
    enum Name: CaseIterable, Sendable {
        case close, minimize, zoom
    }

    static let all: [WindowAction] = [
        .close,
        .minimize,
        .zoom,
    ]

    /// No `default`: a case added to the wire does not compile here until it has a name, and then the samples fail their test until it has a sample and its bytes.
    static func name(of value: WindowAction) -> Name {
        switch value {
        case .close: .close
        case .minimize: .minimize
        case .zoom: .zoom
        }
    }

    static let golden: [Name: String] = [
        .close: #""close""#,
        .minimize: #""minimize""#,
        .zoom: #""zoom""#,
    ]
}

enum SpaceDirectionWireSamples: WireSampleSet {
    enum Name: CaseIterable, Sendable {
        case left, right
    }

    static let all: [SpaceDirection] = [
        .left,
        .right,
    ]

    /// No `default`: a case added to the wire does not compile here until it has a name, and then the samples fail their test until it has a sample and its bytes.
    static func name(of value: SpaceDirection) -> Name {
        switch value {
        case .left: .left
        case .right: .right
        }
    }

    static let golden: [Name: String] = [
        .left: #""left""#,
        .right: #""right""#,
    ]
}

enum RemoteEntryKindWireSamples: WireSampleSet {
    enum Name: CaseIterable, Sendable {
        case file, folder
    }

    static let all: [RemoteEntryKind] = [
        .file,
        .folder,
    ]

    /// No `default`: a case added to the wire does not compile here until it has a name, and then the samples fail their test until it has a sample and its bytes.
    static func name(of value: RemoteEntryKind) -> Name {
        switch value {
        case .file: .file
        case .folder: .folder
        }
    }

    static let golden: [Name: String] = [
        .file: #""file""#,
        .folder: #""folder""#,
    ]
}

enum TerminalAttentionKindWireSamples: WireSampleSet {
    enum Name: CaseIterable, Sendable {
        case confirmation, password
    }

    static let all: [TerminalAttentionKind] = [
        .confirmation,
        .password,
    ]

    /// No `default`: a case added to the wire does not compile here until it has a name, and then the samples fail their test until it has a sample and its bytes.
    static func name(of value: TerminalAttentionKind) -> Name {
        switch value {
        case .confirmation: .confirmation
        case .password: .password
        }
    }

    static let golden: [Name: String] = [
        .confirmation: #""confirmation""#,
        .password: #""password""#,
    ]
}

enum RemoteFileKindWireSamples: WireSampleSet {
    enum Name: CaseIterable, Sendable {
        case text, image, svg, pdf, video
    }

    static let all: [RemoteFileKind] = [
        .text,
        .image,
        .svg,
        .pdf,
        .video,
    ]

    /// No `default`: a case added to the wire does not compile here until it has a name, and then the samples fail their test until it has a sample and its bytes.
    static func name(of value: RemoteFileKind) -> Name {
        switch value {
        case .text: .text
        case .image: .image
        case .svg: .svg
        case .pdf: .pdf
        case .video: .video
        }
    }

    static let golden: [Name: String] = [
        .text: #""text""#,
        .image: #""image""#,
        .svg: #""svg""#,
        .pdf: #""pdf""#,
        .video: #""video""#,
    ]
}

enum PreviewFailureWireSamples: WireSampleSet {
    enum Name: CaseIterable, Sendable {
        case invalidRequest, notAllowed, notListening, timedOut, tooLarge, busy, disconnected, failed
    }

    static let all: [PreviewFailure] = [
        .invalidRequest,
        .notAllowed,
        .notListening,
        .timedOut,
        .tooLarge,
        .busy,
        .disconnected,
        .failed,
    ]

    /// No `default`: a case added to the wire does not compile here until it has a name, and then the samples fail their test until it has a sample and its bytes.
    static func name(of value: PreviewFailure) -> Name {
        switch value {
        case .invalidRequest: .invalidRequest
        case .notAllowed: .notAllowed
        case .notListening: .notListening
        case .timedOut: .timedOut
        case .tooLarge: .tooLarge
        case .busy: .busy
        case .disconnected: .disconnected
        case .failed: .failed
        }
    }

    static let golden: [Name: String] = [
        .invalidRequest: #""invalidRequest""#,
        .notAllowed: #""notAllowed""#,
        .notListening: #""notListening""#,
        .timedOut: #""timedOut""#,
        .tooLarge: #""tooLarge""#,
        .busy: #""busy""#,
        .disconnected: #""disconnected""#,
        .failed: #""failed""#,
    ]
}
