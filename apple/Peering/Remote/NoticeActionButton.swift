import SwiftUI

/// The blue capsule under a notice's sentence on the picture.
struct NoticeActionButton: View {
    let title: LocalizedStringKey
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
                .background(ColorPalette.accent, in: Capsule())
        }
        .buttonStyle(RailButtonStyle(scale: 0.94, haptic: true))
        .padding(.top, 6)
    }
}
