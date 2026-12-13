import Foundation

/// What a long press on a Mac file shows. Only what the phone can draw from the file's first bytes is fetched: a picture, a PDF, or text. A video, a song, an archive or an office document would cost a download to show nothing but noise, so those show a card with the name, size and date instead.
public enum FilePeek: Equatable, Sendable {
    case contents
    case card

    private static let drawnDocuments: Set<String> = ["txt", "md", "pdf", "csv", "log", "rtf"]

    public static func of(name: String, isDirectory: Bool) -> FilePeek {
        switch FileKind.of(name: name, isDirectory: isDirectory) {
        case .image, .code:
            return .contents
        case .document:
            return drawnDocuments.contains((name as NSString).pathExtension.lowercased()) ? .contents : .card
        case .other:
            // No extension is usually a text file: a Makefile, a LICENSE, a dotfile.
            return (name as NSString).pathExtension.isEmpty ? .contents : .card
        case .folder, .video, .audio, .archive, .executable:
            return .card
        }
    }
}
