import Foundation

/// What a browser row shows a file as, read from its name alone: the Mac's listing carries no type.
public enum FileKind: Sendable, Equatable {
    case folder, image, video, audio, archive, code, document, executable, other

    public static func of(name: String, isDirectory: Bool, isExecutable: Bool = false) -> FileKind {
        if isDirectory { return .folder }
        let ext = (name as NSString).pathExtension.lowercased()
        if let kind = byExtension[ext] { return kind }
        return isExecutable ? .executable : .other
    }

    private static let byExtension: [String: FileKind] = {
        var table: [String: FileKind] = [:]
        let groups: [(FileKind, [String])] = [
            (.image, ["png", "jpg", "jpeg", "gif", "heic", "webp", "svg", "tiff", "bmp", "ico"]),
            (.video, ["mov", "mp4", "m4v", "avi", "mkv", "webm"]),
            (.audio, ["mp3", "m4a", "wav", "aac", "flac", "aiff"]),
            (.archive, ["zip", "tar", "gz", "tgz", "bz2", "xz", "7z", "rar", "dmg"]),
            (.code, ["swift", "js", "ts", "tsx", "jsx", "py", "rb", "go", "rs", "c", "h", "m", "cpp", "java", "kt",
                     "sh", "zsh", "json", "yml", "yaml", "toml", "html", "css", "xml", "sql", "php"]),
            (.document, ["txt", "md", "pdf", "rtf", "doc", "docx", "pages", "csv", "xlsx", "numbers", "key", "pptx", "log"]),
        ]
        for (kind, extensions) in groups { for ext in extensions { table[ext] = kind } }
        return table
    }()
}
