#if DEBUG
import SwiftUI

#Preview("Folder listing") {
    FileBrowserPanel(
        path: FilesPreviewData.folder,
        directory: FilesPreviewData.directory,
        isLoading: false,
        failure: nil,
        showsHidden: false,
        onOpen: { _ in },
        onNavigate: { _ in },
        onReload: {}
    )
    .darkPreviewCanvas()
}

#Preview("Hidden files shown") {
    FileBrowserPanel(
        path: FilesPreviewData.folder,
        directory: FilesPreviewData.directory,
        isLoading: false,
        failure: nil,
        showsHidden: true,
        onOpen: { _ in },
        onNavigate: { _ in },
        onReload: {}
    )
    .darkPreviewCanvas()
}

#Preview("Loading") {
    FileBrowserPanel(
        path: FilesPreviewData.folder,
        directory: nil,
        isLoading: true,
        failure: nil,
        showsHidden: false,
        onOpen: { _ in },
        onNavigate: { _ in },
        onReload: {}
    )
    .darkPreviewCanvas()
}

#Preview("Empty folder") {
    FileBrowserPanel(
        path: FilesPreviewData.folder,
        directory: RemoteDirectory(entries: [], isTruncated: false),
        isLoading: false,
        failure: nil,
        showsHidden: false,
        onOpen: { _ in },
        onNavigate: { _ in },
        onReload: {}
    )
    .darkPreviewCanvas()
}

#Preview("Could not list the folder") {
    FileBrowserPanel(
        path: FilesPreviewData.folder,
        directory: nil,
        isLoading: false,
        failure: "Permission denied",
        showsHidden: false,
        onOpen: { _ in },
        onNavigate: { _ in },
        onReload: {}
    )
    .darkPreviewCanvas()
}

#Preview("Listing cut short") {
    FileBrowserPanel(
        path: FilesPreviewData.folder,
        directory: RemoteDirectory(entries: FilesPreviewData.entries, isTruncated: true),
        isLoading: false,
        failure: nil,
        showsHidden: false,
        onOpen: { _ in },
        onNavigate: { _ in },
        onReload: {}
    )
    .darkPreviewCanvas()
}
#endif
