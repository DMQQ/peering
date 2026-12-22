import SwiftUI
import UIKit

/// Where to get the Mac app, as a link and a copy button: the person is on the phone and the download is on the Mac.
struct MacDownloadRow: View {
    @State private var addressCopied = false

    /// The whole path, not the host: `getpeering.app` alone lands a tap further from the file, and the copy button must copy what is written.
    private static let address = "getpeering.app/download"

    var body: some View {
        HStack(spacing: 4) {
            Link(destination: PeeringSite.download) {
                HStack(spacing: 12) {
                    Image(systemName: "arrow.down")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(ColorPalette.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Download for Mac")
                            .font(.headline)
                            .foregroundStyle(ColorPalette.ink)
                        Text(Self.address)
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                    Spacer(minLength: 4)
                }
                .padding(10)
                .contentShape(Rectangle())
            }
            .buttonStyle(RailButtonStyle(scale: 0.98))
            .accessibilityLabel("Download Peering for Mac from getpeering.app")

            copyButton
        }
        .padding(.trailing, 6)
        .background(ColorPalette.ink.opacity(0.07), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var copyButton: some View {
        Button {
            UIPasteboard.general.string = Self.address
            addressCopied = true
            Task {
                try? await Task.sleep(for: .seconds(2))
                addressCopied = false
            }
        } label: {
            Image(systemName: addressCopied ? "checkmark" : "doc.on.doc")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(addressCopied ? ColorPalette.ink : .white.opacity(0.7))
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(RailButtonStyle(scale: 0.94))
        .accessibilityLabel(addressCopied ? "Address copied" : "Copy the download address")
    }
}
