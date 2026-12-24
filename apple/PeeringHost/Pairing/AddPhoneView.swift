import AppKit
import RemoteCore
import SwiftUI

/// Everything it takes to get a phone onto this Mac, in one place.
struct AddPhoneView: View {
    @Environment(HostModel.self) private var model
    @State private var localAddress: String?
    @State private var showsStoreCode = false

    private static let appStore = URL(string: "https://apps.apple.com/app/id6812658408")

    var body: some View {
        HStack(alignment: .top, spacing: 24) {
            hostCode
            VStack(alignment: .leading, spacing: 16) {
                Text("Add your iPhone")
                    .font(HostDisplayFont.display(22))
                    .accessibilityAddTraits(.isHeader)
                step(1, "Get Peering on your iPhone") { appStoreRow }
                step(2, "Open it near this Mac") {
                    Text("On the same network it finds this Mac by itself, and shows a code to confirm the first time.")
                        .hostBody()
                }
                step(3, "Somewhere else?") {
                    Text("Scan the large code from Peering. It reaches this Mac from any network.")
                        .hostBody()
                }
                if let localAddress {
                    Text("By address: \(localAddress + ":" + String(model.boundPort))")
                        .hostCaption(HostPalette.faint)
                        .textSelection(.enabled)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 8)
        .task { localAddress = localIPv4Address() }
    }

    @ViewBuilder
    private var hostCode: some View {
        if PairingPayload.canonicalIdentifier(model.deviceID) != nil {
            VStack(spacing: 10) {
                QRCodeView(payload: PairingPayload.encode(hostID: model.deviceID), side: 200, label: "This Mac's device ID, as a QR code")
                    // A Mac that is not hosting is not registered with the relay.
                    .opacity(model.status.isListening ? 1 : 0.3)
                Button("Copy ID") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(model.deviceID, forType: .string)
                }
                .buttonStyle(.hostSecondary)
                .help(model.deviceID)
            }
        }
    }

    /// The download code is asked for: standing next to the pairing code, the two read as a choice.
    @ViewBuilder
    private var appStoreRow: some View {
        if let url = Self.appStore {
            WrappingRow {
                Link(destination: url) {
                    Label("Open the App Store page", systemImage: "arrow.up.right")
                }
                Button {
                    showsStoreCode = true
                } label: {
                    Label("Show code", systemImage: "qrcode")
                }
                .popover(isPresented: $showsStoreCode) {
                    VStack(spacing: 12) {
                        QRCodeView(payload: url.absoluteString, side: 180, label: "App Store link, as a QR code")
                        Text("Point the iPhone camera at this code.")
                            .hostBody()
                    }
                    .padding(18)
                }
            }
            .buttonStyle(.hostSecondary)
        }
    }

    private func step<Content: View>(_ number: Int, _ title: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(verbatim: "\(number)")
                .font(.system(size: 12, weight: .bold))
                .frame(width: 22, height: 22)
                .background(HostPalette.raised, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 13, weight: .semibold))
                content()
            }
        }
    }
}
