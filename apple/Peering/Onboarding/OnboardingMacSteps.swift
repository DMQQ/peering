import SwiftUI

/// Getting the Mac app: the download, the two things to do after it, and why it is not in the App Store one tap away.
struct OnboardingMacSteps: View {
    let whyDownload: String

    @State private var showsWhy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            MacDownloadRow()
            step(1, String(localized: "Open it, on the same Wi-Fi"))
            step(2, String(localized: "Choose your Mac"))

            Button {
                showsWhy = true
            } label: {
                Label("Why a download?", systemImage: "questionmark.circle")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.6))
                    .frame(minHeight: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(RailButtonStyle(scale: 0.97))
            .popover(isPresented: $showsWhy) {
                Text(whyDownload)
                    .font(.footnote)
                    .frame(width: 280)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(16)
                    .presentationCompactAdaptation(.popover)
            }
        }
    }

    private func step(_ number: Int, _ title: String) -> some View {
        HStack(spacing: 12) {
            Text(number, format: .number)
                .font(.footnote.weight(.bold).monospacedDigit())
                .foregroundStyle(ColorPalette.ink)
                .frame(width: 24, height: 24)
                .background(ColorPalette.ink.opacity(0.12), in: Circle())
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(ColorPalette.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
