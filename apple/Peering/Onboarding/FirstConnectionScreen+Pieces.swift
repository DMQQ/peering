import RemoteCore
import SwiftUI
import UIKit

extension FirstConnectionScreen {
    var alternatives: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                alternative(String(localized: "Scan QR code"), systemImage: "qrcode.viewfinder") { showsScanner = true }
                alternative(String(localized: "Enter address"), systemImage: "keyboard") { showsManualConnection = true }
            }
            alternative(String(localized: "On another network? Use its device ID"), systemImage: "globe") { showsDeviceID = true }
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
        .modifier(ChoiceSurface(isInCard: model.isAddingMac))
    }

    /// The camera is the sheet's whole content, so it is running the moment the sheet is up. A Mac's own QR carries its ID, which is all this step needs: the Mac then asks for the code like any other.
    var scanner: some View {
        NavigationStack {
            PairingCodeScanner { payload in
                guard let hostID = try? PairingPayload.hostID(from: payload) else {
                    scanNote = String(localized: "That is not a Mac's code. Scan the QR code in the sidebar of the Peering app on your Mac.")
                    return false
                }
                scanNote = nil
                showsScanner = false
                model.openHostLink(hostID: hostID)
                return true
            }
            .overlay(alignment: .bottom) {
                if let scanNote {
                    Text(scanNote)
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(.regularMaterial, in: Capsule())
                        .padding(.horizontal, 24)
                        .padding(.bottom, 28)
                }
            }
            .ignoresSafeArea()
            .navigationTitle("Scan your Mac")
            .navigationBarTitleDisplayMode(.inline)
            .sheetToolbar(onCancel: { showsScanner = false })
        }
        .presentationDetents([.medium, .large])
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
        .modifier(ChoiceSurface(isInCard: model.isAddingMac))
    }

    var macList: some View {
        VStack(spacing: 8) {
            ForEach(found) { host in
                Button {
                    model.connect(to: .discovered(host))
                } label: {
                    HStack(spacing: 12) {
                        MacThumbnail(hostID: host.id, status: .online)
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
                .modifier(ChoiceSurface(isInCard: model.isAddingMac))
            }
        }
    }
}

extension FirstConnectionScreen {
    /// A step's controls, in the server form's card when this is the sheet.
    func stepBox<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) { content() }
            .padding(model.isAddingMac ? 14 : 0)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(model.isAddingMac ? AnyShapeStyle(.white.opacity(0.07)) : AnyShapeStyle(.clear), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

/// What makes a choice read as a button: a raised tile on the open page, a lighter fill inside a card.
struct ChoiceSurface: ViewModifier {
    let isInCard: Bool

    func body(content: Content) -> some View {
        if isInCard {
            content.background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        } else {
            content.rowSurface()
        }
    }
}

struct SheetPage: ViewModifier {
    let isOn: Bool

    func body(content: Content) -> some View {
        if isOn { content.pageBackdrop() } else { content }
    }
}

