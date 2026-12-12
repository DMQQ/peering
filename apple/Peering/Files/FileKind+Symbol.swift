import PeeringKit
import RemoteCore
import SwiftUI

extension FileKind {
    var symbol: String {
        switch self {
        case .folder: "folder.fill"
        case .image: "photo"
        case .video: "film"
        case .audio: "music.note"
        case .archive: "doc.zipper"
        case .code: "chevron.left.forwardslash.chevron.right"
        case .document: "doc.text"
        case .executable: "terminal"
        case .other: "doc"
        }
    }

    /// Folders take the palette's one accent so they stand apart at a glance; every file stays in the neutral greys.
    var tint: Color {
        self == .folder ? ColorPalette.accent : ColorPalette.ink.opacity(0.6)
    }
}

extension RemoteDirectoryEntry {
    var kind: FileKind { FileKind.of(name: name, isDirectory: isDirectory, isExecutable: isExecutable) }
}
