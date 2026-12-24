import SwiftUI

/// The Mac's folders in a sheet over the session, to bring a file to this phone: each folder a page, a file saved on a tap and handed to the share sheet.
struct MacFilePicker: View {
    @Environment(\.dismiss) private var dismiss
    @State private var pages: [Page] = []
    var destinationAction: DestinationAction?
    /// The folder the first page shows; the Mac's home without one.
    var startPath: String?

    private enum Page: Hashable {
        case folder(String)
        case file(String)
    }

    var body: some View {
        NavigationStack(path: $pages) {
            page(startPath)
                .navigationDestination(for: Page.self) { destination($0) }
        }
        .accessibilityIdentifier("macFilePicker")
    }

    @ViewBuilder
    private func destination(_ page: Page) -> some View {
        switch page {
        case .folder(let path): self.page(path)
        case .file(let path): MacFilePreviewScreen(path: path)
        }
    }

    private func page(_ path: String?) -> some View {
        MacFilesScreen(
            path: path,
            push: { go(to: $0) },
            close: { dismiss() },
            preview: { pages.append(.file($0)) },
            picksToSave: true,
            destinationAction: destinationAction
        )
    }

    /// Going up to a folder already on the stack pops back to it, so the back button never stacks the same folder twice. The folder the first page was drilled from is the root page, which is not on the stack.
    private func go(to path: String) {
        if let index = pages.firstIndex(of: .folder(path)) {
            pages.removeSubrange((index + 1)...)
        } else if case .folder(let first)? = pages.first, (first as NSString).deletingLastPathComponent == path {
            pages.removeAll()
        } else {
            pages.append(.folder(path))
        }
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
