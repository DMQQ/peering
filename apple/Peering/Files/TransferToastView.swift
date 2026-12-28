import SwiftUI
import UIKit

/// Progress of a transfer, over everything and with no way to swipe it off: a transfer ends when the app is suspended, so the person has to be told to stay.
struct TransferToastView: View {
    let model: SessionModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// At the accessibility sizes Cancel goes under the words, which then have the card's width.
    private var isStacked: Bool { dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        ZStack(alignment: .top) {
            Color.clear
            if let transfer = model.transferToast {
                card(transfer)
                    // It cannot be swiped off, so it stops where the offer card does on a page: at the largest size the name was cut to a few characters.
                    .dynamicTypeSize(...DynamicTypeSize.largestOverPage)
                    .padding(.horizontal, 12)
                    .padding(.top, 6)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(Motion.settle, value: model.transferToast)
    }

    private func card(_ transfer: TransferToastState) -> some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        let layout = isStacked ? AnyLayout(VStackLayout(alignment: .trailing, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            HStack(spacing: 12) {
                ProgressView().controlSize(.small)
                VStack(alignment: .leading, spacing: 2) {
                    Text(transfer.text)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white)
                        // The count at the front and the name at the back both matter.
                        .lineLimit(isStacked ? 2 : 1)
                        .truncationMode(.middle)
                    Text("Keep Peering open until this finishes.")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.6))
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 0)
            }
            Button(String(localized: "Cancel")) { model.cancelTransfer(transfer) }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.white.opacity(0.8))
                // Never squeezed: the name gives way first, and a narrowed button broke the word across two lines.
                .lineLimit(1)
                .fixedSize()
                .accessibilityIdentifier("transferToast.cancel")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        // Opaque under its tone: it lies over whatever screen or sheet is up.
        .background { shape.fill(ColorPalette.backdrop.opacity(0.97)).overlay(shape.fill(ColorPalette.surface)) }
        // The offer card's shadow: over a sheet the tone alone is the sheet's own.
        .shadow(color: .black.opacity(0.5), radius: 20, y: 10)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { TransferToastWindow.toastFrame = $0 }
    }
}

/// Above sheets and full-screen covers, which a view overlay on the root would sit under. Only the card takes touches.
@MainActor
final class TransferToastWindow {
    static let shared = TransferToastWindow()
    static var toastFrame: CGRect = .zero

    private var window: UIWindow?

    func show(_ model: SessionModel) {
        guard window == nil,
              let scene = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState == .foregroundActive })
        else { return }
        let window = ToastPassthroughWindow(windowScene: scene)
        // Under the banner window, which carries answers the person must see.
        window.windowLevel = .alert
        window.backgroundColor = .clear
        let host = UIHostingController(rootView: TransferToastView(model: model))
        host.view.backgroundColor = .clear
        window.rootViewController = host
        window.isHidden = false
        self.window = window
    }

    func hide() {
        window?.isHidden = true
        window = nil
        Self.toastFrame = .zero
    }
}

private final class ToastPassthroughWindow: UIWindow {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let frame = MainActor.assumeIsolated { TransferToastWindow.toastFrame }
        guard frame.insetBy(dx: -6, dy: -6).contains(point) else { return nil }
        return super.hitTest(point, with: event)
    }
}

extension View {
    /// Raises the toast window while a transfer runs and takes it down shortly after the last one ends, so the card has time to leave.
    func showsTransferToast() -> some View { modifier(ShowsTransferToast()) }
}

private struct ShowsTransferToast: ViewModifier {
    @Environment(SessionModel.self) private var model

    func body(content: Content) -> some View {
        content.onChange(of: model.transferToast != nil, initial: true) { _, running in
            if running {
                TransferToastWindow.shared.show(model)
            } else {
                Task {
                    try? await Task.sleep(for: .milliseconds(500))
                    if model.transferToast == nil { TransferToastWindow.shared.hide() }
                }
            }
        }
    }
}
