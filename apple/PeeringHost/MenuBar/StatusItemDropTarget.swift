import AppKit

/// Takes files dropped on the menu bar icon. The status item's button is the system's and cannot be subclassed, so its window is registered for file drags and this, as the window's delegate, answers them: a window passes the dragging messages its views do not handle to its delegate.
@MainActor
final class StatusItemDropTarget: NSObject, NSWindowDelegate, NSDraggingDestination {
    private weak var button: NSStatusBarButton?
    private let onDrop: ([URL]) -> Void

    init(button: NSStatusBarButton, onDrop: @escaping ([URL]) -> Void) {
        self.button = button
        self.onDrop = onDrop
        super.init()
    }

    /// False while the item has no window yet; the caller tries again on the next turn of the run loop.
    func attach() -> Bool {
        guard let window = button?.window else { return false }
        window.registerForDraggedTypes([.fileURL])
        window.delegate = self
        return true
    }

    func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard !Self.fileURLs(in: sender).isEmpty else { return [] }
        button?.highlight(true)
        return .copy
    }

    func draggingExited(_ sender: NSDraggingInfo?) {
        button?.highlight(false)
    }

    func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        button?.highlight(false)
        let urls = Self.fileURLs(in: sender)
        guard !urls.isEmpty else { return false }
        onDrop(urls)
        return true
    }

    private static func fileURLs(in info: NSDraggingInfo) -> [URL] {
        info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    }
}
