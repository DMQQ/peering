import RemoteCore
import SwiftUI
import UIKit

extension FirstConnectionScreen {
    var alternatives: some View {
        HStack(spacing: 8) {
            alternative(String(localized: "Scan QR code"), systemImage: "qrcode.viewfinder") { showsScanner = true }
            alternative(String(localized: "Enter address"), systemImage: "keyboard") { showsManualConnection = true }
        }
    }

    private func alternative(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.footnote.weight(.medium))
                .foregroundStyle(ColorPalette.ink)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(RailButtonStyle(scale: 0.97))
        .rowSurface()
    }

    var installLink: some View {
        HStack(spacing: 4) {
            Link(destination: PeeringSite.download) {
                HStack {
                    Text("getpeering.app/download")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(ColorPalette.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 8)
                    Image(systemName: "arrow.up.right").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                }
                .padding(.leading, 14)
                .frame(minHeight: 48)
                .contentShape(Rectangle())
            }
            .tint(ColorPalette.ink)
            Button {
                UIPasteboard.general.string = "getpeering.app/download"
                addressCopied = true
                Task {
                    try? await Task.sleep(for: .seconds(2))
                    addressCopied = false
                }
            } label: {
                Image(systemName: addressCopied ? "checkmark" : "doc.on.doc")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(addressCopied ? ColorPalette.ink : .secondary)
                    .frame(width: 48, height: 48)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(addressCopied ? "Address copied" : "Copy the download address")
        }
        .rowSurface()
    }

    var macList: some View {
        VStack(spacing: 8) {
            ForEach(found) { host in
                Button {
                    model.connect(to: .discovered(host))
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "macbook").font(.title3).foregroundStyle(ColorPalette.ink)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(host.name).font(.subheadline.weight(.semibold)).foregroundStyle(ColorPalette.ink)
                            Text("Tap to connect").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 14)
                    .frame(minHeight: 56)
                    .contentShape(Rectangle())
                }
                .buttonStyle(RailButtonStyle(scale: 0.98))
                .rowSurface()
            }
        }
    }
}
