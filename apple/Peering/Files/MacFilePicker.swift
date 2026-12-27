import SwiftUI

/// The Mac's folders in a sheet over the session, to bring a file to this phone: one page whose folder changes in place, and a file's preview as the page above it.
struct MacFilePicker: View {
    @Environment(\.dismiss) private var dismiss
    @State private var previews: [FilePreview] = []
    var destinationAction: DestinationAction?
    /// The folder the picker opens in; the Mac's home without one.
    var startPath: String?

    private struct FilePreview: Hashable {
        let path: String
    }

    var body: some View {
        NavigationStack(path: $previews) {
            MacFilesScreen(
                path: startPath,
                close: { dismiss() },
                preview: { previews.append(FilePreview(path: $0)) },
                picksToSave: true,
                destinationAction: destinationAction
            )
            .navigationDestination(for: FilePreview.self) { MacFilePreviewScreen(path: $0.path) }
        }
        .accessibilityIdentifier("macFilePicker")
    }
}

extension View {
    func macFilePicker(isPresented: Binding<Bool>) -> some View {
        sheet(isPresented: isPresented) {
            MacFilePicker()
                .presentationDragIndicator(.visible)
                .formSheetBackground()
        }
    }
}
