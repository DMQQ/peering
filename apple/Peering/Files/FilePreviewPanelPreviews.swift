#if DEBUG
import SwiftUI

#Preview("Text file") {
    FilePreviewPanel(preview: FilesPreviewData.readme, failure: nil)
        .darkPreviewCanvas()
}

#Preview("Long file read to the cap") {
    FilePreviewPanel(preview: FilesPreviewData.longFile, failure: nil)
        .darkPreviewCanvas()
}

#Preview("Could not read") {
    FilePreviewPanel(preview: FilesPreviewData.readme, failure: "The Mac stopped answering.")
        .darkPreviewCanvas()
}

#Preview("Save failed") {
    FilePreviewPanel(preview: FilesPreviewData.readme, failure: nil, saveFailure: "The disk is full.")
        .darkPreviewCanvas()
}
#endif
