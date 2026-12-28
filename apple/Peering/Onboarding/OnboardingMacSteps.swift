import SwiftUI

/// Getting the Mac app: three things to do, with the address as a link and the two actions side by side.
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

            VStack(alignment: .leading, spacing: 8) {
                pair {
                    ShareLink(item: PeeringSite.download) {
                        capsule {
                            Image(systemName: "square.and.arrow.up")
                            Text("Send link")
                        }
                    }
                    .buttonStyle(RailButtonStyle(scale: 0.97, haptic: true))

                    Button {
                        withAnimation(Motion.settle) { showsWhy.toggle() }
                    } label: {
                        capsule {
                            Text("Why a download?")
                            Image(systemName: "chevron.down")
                                .rotationEffect(.degrees(showsWhy ? 180 : 0))
                        }
                    }
                    .buttonStyle(RailButtonStyle(scale: 0.97))
                    .accessibilityValue(showsWhy ? Text("Expanded") : Text("Collapsed"))
                }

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

    /// Side by side, or one over the other where a large text size leaves the words no room.
    private func pair(@ViewBuilder _ buttons: () -> some View) -> some View {
        let buttons = buttons()
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) { buttons }
            VStack(spacing: 8) { buttons }
        }
    }

    private func capsule(@ViewBuilder content: () -> some View) -> some View {
        HStack(spacing: 6, content: content)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(ColorPalette.ink)
            // Two to a row, and some languages' words are long.
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(ColorPalette.ink.opacity(0.07), in: Capsule())
            .contentShape(Capsule())
    }

    private func line(_ number: Int, _ words: Text, link: Bool = false) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Text(number, format: .number)
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(.white)
                .dynamicTypeSize(...DynamicTypeSize.largestOverPicture)
                .frame(width: 30, height: 30)
                .background(ColorPalette.accent, in: Circle())
            VStack(alignment: .leading, spacing: 4) {
                words.foregroundStyle(ColorPalette.ink)
                if link {
                    Link(destination: PeeringSite.download) {
                        HStack(spacing: 5) {
                            Text(Self.address)
                            Image(systemName: "arrow.up.right")
                                .font(.footnote.weight(.bold))
                                .accessibilityHidden(true)
                        }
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
