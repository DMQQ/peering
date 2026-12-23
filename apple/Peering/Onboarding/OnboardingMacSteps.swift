import SwiftUI
import UIKit

/// Getting the Mac app: three things to do in plain type, with the link one tap from the Mac.
struct OnboardingMacSteps: View {
    let whyDownload: String

    @State private var showsWhy = false
    @State private var addressCopied = false

    /// The whole path, not the host: `getpeering.app` alone lands a tap further from the file, and the copy button must copy what is written.
    private static let address = "getpeering.app/download"

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 12) {
                line(1, String(localized: "On your Mac, open \(Self.address)"))
                line(2, String(localized: "Open Peering there, on the same Wi-Fi"))
                line(3, String(localized: "Choose your Mac here"))
            }

            HStack(spacing: 24) {
                ShareLink(item: PeeringSite.download) { Text("Send link to my Mac") }
                Button(addressCopied ? String(localized: "Link copied") : String(localized: "Copy link"), action: copy)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(ColorPalette.accent)
            .frame(minHeight: 44)

            Button("Why a download?") { showsWhy = true }
                .font(.footnote)
                .foregroundStyle(ColorPalette.onGlassTertiary)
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

    private func line(_ number: Int, _ words: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text(number, format: .number)
                .monospacedDigit()
                .foregroundStyle(ColorPalette.onGlassTertiary)
            Text(words)
                .foregroundStyle(ColorPalette.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.body)
        .accessibilityElement(children: .combine)
    }

    private func copy() {
        UIPasteboard.general.string = Self.address
        addressCopied = true
        Task {
            try? await Task.sleep(for: .seconds(2))
            addressCopied = false
        }
    }
}
