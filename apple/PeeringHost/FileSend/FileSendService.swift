import AppKit

/// Finder's "Send to iPhone with Peering", declared under `NSServices` in the Info.plist. The method's name is that entry's `NSMessage`, so the two change together.
@MainActor
final class FileSendService: NSObject {
    private let send: ([URL]) -> Void

    init(send: @escaping ([URL]) -> Void) {
        self.send = send
        super.init()
    }

    @objc func sendFilesToPhone(_ pasteboard: NSPasteboard, userData: String, error: AutoreleasingUnsafeMutablePointer<NSString>) {
        let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        guard !urls.isEmpty else {
            error.pointee = String(localized: "Choose a file or folder in Finder to send it.") as NSString
            return
        }
        send(urls)
    }
}
