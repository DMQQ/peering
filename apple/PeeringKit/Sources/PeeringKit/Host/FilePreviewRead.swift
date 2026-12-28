import Foundation
import RemoteCore

/// How far a file is read for a preview, and what the bytes read are sent as. Pure: the host does the reading.
public enum FilePreviewRead {
    /// The most a preview carries of a file that is read, and of one that is drawn.
    public struct Caps: Sendable, Equatable {
        public var text: Int
        public var drawn: Int

        public init(text: Int, drawn: Int) {
            self.text = text
            self.drawn = drawn
        }
    }

    /// The head, which decides what the file is and so how much of the rest is worth carrying.
    public static func probeLength(totalBytes: Int) -> Int {
        min(totalBytes, RemoteFileKind.probeBytes)
    }

    /// How many bytes the preview carries, the head included. A video's head is all of it: the phone fetches the rest by range, to disk.
    public static func byteLimit(kind: RemoteFileKind, probedBytes: Int, totalBytes: Int, caps: Caps) -> Int {
        if kind == .video { return probedBytes }
        return min(totalBytes, kind.isDrawn ? caps.drawn : caps.text)
    }

    /// The bytes as they are sent: a picture, a PDF and a video as read, text and SVG as whole characters. Nil when what should be text is not.
    public static func shown(_ data: Data, as kind: RemoteFileKind) -> Data? {
        switch kind {
        case .image, .pdf, .video:
            return data
        case .text, .svg:
            // Up to three bytes are trimmed first, in case the cap cut through a UTF-8 character.
            var text = data
            var dropped = 0
            while dropped < 3, String(data: text, encoding: .utf8) == nil, !text.isEmpty {
                text = text.dropLast()
                dropped += 1
            }
            return String(data: text, encoding: .utf8) == nil ? nil : text
        }
    }
}
