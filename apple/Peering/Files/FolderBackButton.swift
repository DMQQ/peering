import PeeringKit
import SwiftUI
import UIKit

/// The back button of a folder page: the chevron alone, as the title's trail already names what is above. Hiding the system button drops the edge swipe, which ``EdgeSwipeBack`` puts back.
struct FolderBackButton: ViewModifier {
    let path: String?
    /// At this folder there is no parent button: the system one leaves the browser.
    var floor: String?
    let openParent: (String) -> Void

    func body(content: Content) -> some View {
        // One shape with or without a parent: a page that changes folder in place would be rebuilt, and its list's state lost, each time it reached or left the floor.
        content
            .navigationBarBackButtonHidden(parent != nil)
            .background { if parent != nil { EdgeSwipeBack() } }
            .toolbar {
                if let parent {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { openParent(parent) } label: {
                            Image(systemName: "chevron.left").fontWeight(.semibold)
                        }
                        .accessibilityLabel("Back to \(FolderTopBar.title(of: parent, floor: floor))")
                    }
                }
            }
    }

    private var parent: String? { AgentFolderPath.parent(of: path, floor: floor) }
}

/// A hidden system back button also disables the navigation controller's edge-swipe pop; this re-enables it on the controller that hosts the page.
private struct EdgeSwipeBack: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Resolver { Resolver() }
    func updateUIViewController(_ controller: Resolver, context: Context) {}

    final class Resolver: UIViewController {
        override func didMove(toParent parent: UIViewController?) {
            super.didMove(toParent: parent)
            // Not on a stack's first page: it has nothing to pop, and the swipe is left as the system set it for the pages pushed over it.
            guard let navigation = navigationController, navigation.viewControllers.count > 1 else { return }
            navigation.interactivePopGestureRecognizer?.delegate = nil
            navigation.interactivePopGestureRecognizer?.isEnabled = true
        }
    }
}

extension View {
    func folderBackButton(of path: String?, floor: String? = nil, openParent: @escaping (String) -> Void) -> some View {
        modifier(FolderBackButton(path: path, floor: floor, openParent: openParent))
    }
}

#if DEBUG
#Preview("Folder below the home folder") {
    Text("Sources")
        .foregroundStyle(ColorPalette.ink)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .folderBackButton(of: FilesPreviewData.folder + "/Sources", floor: "/Users/demo") { _ in }
        .darkPreviewCanvas()
}
#endif
