import SwiftUI

/// Getting the Mac app: three things to do, with the address and the ways to get it to the Mac written as links.
struct OnboardingMacSteps: View {
    let whyDownload: String

    @State private var showsWhy = false

    /// The whole path, not the host: `getpeering.app` alone lands a tap further from the file.
    private static let address = "getpeering.app/download"

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 14) {
                line(1, Text("On your Mac, open"), link: true)
                line(2, Text("Open Peering there, on the same Wi-Fi"))
                line(3, Text("Choose your Mac here"))
            }

            ShareLink(item: PeeringSite.download) {
                Text("Send the link to my Mac").underline()
            }
            .font(.body.weight(.semibold))
            .foregroundStyle(ColorPalette.accent)
            .frame(minHeight: 44)

            VStack(alignment: .leading, spacing: 8) {
                Button {
                    withAnimation(Motion.settle) { showsWhy.toggle() }
                } label: {
                    HStack(spacing: 6) {
                        Text("Why a download?").underline()
                        Image(systemName: "chevron.down")
                            .rotationEffect(.degrees(showsWhy ? 180 : 0))
                    }
                    .frame(minHeight: 32)
                }
                .buttonStyle(.plain)
                .font(.footnote.weight(.medium))
                .foregroundStyle(ColorPalette.onGlassSecondary)
                .accessibilityValue(showsWhy ? Text("Expanded") : Text("Collapsed"))

                if showsWhy {
                    Text(whyDownload)
                        .font(.footnote)
                        .foregroundStyle(ColorPalette.onGlassSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .transition(.opacity)
                }
            }
        }
    }

    private func line(_ number: Int, _ words: Text, link: Bool = false) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Text(number, format: .number)
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(ColorPalette.accent, in: Circle())
            VStack(alignment: .leading, spacing: 4) {
                words.foregroundStyle(ColorPalette.ink)
                if link {
                    Link(destination: PeeringSite.download) {
                        Text(Self.address).underline()
                    }
                    .foregroundStyle(ColorPalette.accent)
                }
            }
            .font(.body.weight(.semibold))
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 4)
        }
    }
}
