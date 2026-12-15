import RemoteCore
import SwiftUI
import UniformTypeIdentifiers

/// The ways to keep a previewed file: hand it to another app, put it in a Files folder, or copy its text.
struct PreviewSaveMenu: View {
    let preview: RemoteFilePreview
    let shareURL: URL
    @State private var exportsToFiles = false
    @State private var copied = false

    var body: some View {
        Menu {
            ShareLink(item: shareURL) { Label("Share…", systemImage: "square.and.arrow.up") }
            Button("Save to Files", systemImage: "folder") { exportsToFiles = true }
            if preview.kind == .text {
                Button("Copy contents", systemImage: "doc.on.doc") {
                    UIPasteboard.general.string = preview.text
                    copied = true
                }
            }
        } label: {
            Image(systemName: copied ? "checkmark" : "arrow.down.to.line")
        }
        .accessibilityLabel("Download to this device")
        .fileExporter(isPresented: $exportsToFiles, document: RawFileDocument(data: preview.data), contentType: .data, defaultFilename: shareURL.lastPathComponent) { _ in }
        .task(id: copied) {
            guard copied else { return }
            try? await Task.sleep(for: .seconds(1.5))
            copied = false
        }
    }
}

/// The bytes of a file as they were read, for the system's save-to-Files sheet.
private struct RawFileDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.data]
    let data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
