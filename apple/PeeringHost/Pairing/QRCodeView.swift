import SwiftUI

/// A code on its own white card.
struct QRCodeView: View {
    let payload: String
    let side: CGFloat
    let label: LocalizedStringKey

    var body: some View {
        if let image = qrCodeImage(encoding: payload) {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .frame(width: side, height: side)
                .background(.white)
                .clipShape(RoundedRectangle(cornerRadius: side * 0.08, style: .continuous))
                .accessibilityLabel(label)
        }
    }
}
