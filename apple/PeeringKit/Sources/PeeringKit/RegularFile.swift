import Darwin
import Foundation

public enum RegularFile {
    /// Opening a named pipe for reading blocks until a writer appears, and the file-work slot it holds is never freed, so a path the phone chose is checked here before it is opened.
    public static func exists(at url: URL) -> Bool {
        var info = stat()
        let result = url.withUnsafeFileSystemRepresentation { pointer -> Int32 in
            guard let pointer else { return -1 }
            return stat(pointer, &info)
        }
        return result == 0 && info.st_mode & S_IFMT == S_IFREG
    }
}
