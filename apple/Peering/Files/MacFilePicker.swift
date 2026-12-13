import SwiftUI

/// The Mac's folders in a sheet over the session, to bring a file to this phone: each folder a page, a file saved on a tap and handed to the share sheet.
struct MacFilePicker: View {
    @Environment(\.dismiss) private var dismiss
    @State private var folders: [String] = []

    var body: some View {
        NavigationStack(path: $folders) {
            page(nil)
                .navigationDestination(for: String.self) { page($0) }
        }
        .accessibilityIdentifier("macFilePicker")
    }

    private func page(_ path: String?) -> some View {
        MacFilesScreen(
            path: path,
            push: { folders.append($0) },
            close: { dismiss() },
            preview: { _ in },
            picksToSave: true
        )
    }
}

extension View {
    func macFilePicker(isPresented: Binding<Bool>) -> some View {
        sheet(isPresented: isPresented) {
            MacFilePicker()
                .presentationDragIndicator(.visible)
        }
    }
}
