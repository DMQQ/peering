import RemoteCore
import SwiftUI

extension View {
    func spotlight(isPresented: Binding<Bool>) -> some View {
        modifier(SpotlightPresentation(isPresented: isPresented))
    }
}

/// The panel over the session, and the sheet a found file or folder opens in.
private struct SpotlightPresentation: ViewModifier {
    @Binding var isPresented: Bool
    @State private var opened: RemoteFileMatch?
    @State private var opening: OpeningNote?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Drops out of the top pill it was pulled from, and leaves the same way.
    private var cardTransition: AnyTransition {
        reduceMotion ? .opacity : .scale(scale: 0.92, anchor: .top).combined(with: .offset(y: -20)).combined(with: .opacity)
    }

    func body(content: Content) -> some View {
        content
            .overlay {
                // Two siblings, so each runs its own transition: a child of a removed view does not.
                ZStack(alignment: .top) {
                    if isPresented {
                        // Light: the dark glass card carries itself, and the Mac should stay readable.
                        Color.black.opacity(0.18)
                            .ignoresSafeArea()
                            .onTapGesture { isPresented = false }
                            .accessibilityLabel(Text("Close"))
                            .accessibilityAddTraits(.isButton)
                            .transition(.opacity)
                        SpotlightPanel(openFile: { opened = $0 }, opening: { opening = $0 }, close: { isPresented = false })
                            .transition(cardTransition)
                    }
                }
                .animation(.spring(duration: 0.32, bounce: 0.18), value: isPresented)
            }
            .overlay(alignment: .top) {
                ZStack {
                    if let opening, !isPresented {
                        OpeningNoteView(note: opening) { self.opening = nil }
                            .padding(.top, 72)
                            .transition(reduceMotion ? .opacity : cardTransition)
                    }
                }
                .animation(.spring(duration: 0.3, bounce: 0.14), value: opening?.id)
            }
            .sheet(item: $opened) { match in
                Group {
                    if match.isDirectory {
                        MacFilePicker(startPath: match.path)
                    } else {
                        NavigationStack { MacFilePreviewScreen(path: match.path) }
                    }
                }
                .presentationDragIndicator(.visible)
                .formSheetBackground()
            }
    }
}
