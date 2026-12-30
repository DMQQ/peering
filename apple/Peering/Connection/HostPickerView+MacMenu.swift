import PeeringKit
import RemoteCore
import SwiftUI

extension HomeTab {
    /// The routes to one paired Mac, and what can be done to its entry.
    func connectionMenu(_ hostID: String, reach: SessionModel.Reachability) -> some View {
        Menu {
            Section("Connection") {
                routeButton(String(localized: "Connect via LAN"), systemImage: "wifi", route: .lan, hostID: hostID)
                routeButton(String(localized: "Connect via Relay"), systemImage: "network", route: .relay, hostID: hostID)
                routeButton(
                    String(localized: "Connect via Tailscale"), systemImage: "point.3.connected.trianglepath.dotted",
                    route: .tailnet, hostID: hostID
                )
                if WakeOnLANAccess.isGranted { wakeButton(hostID, reach: reach) }
            }

            Section {
                Button("Rename…", systemImage: "pencil") {
                    renameDraft = model.displayName(forHostID: hostID) ?? ""
                    renameTarget = hostID
                }
                Button(String(localized: "computerPicture.title", defaultValue: "Picture"), systemImage: "desktopcomputer") { pictureTarget = hostID }
                if model.hasMacPassword(hostID: hostID) {
                    Button(String(localized: "Forget Saved Password"), systemImage: "key.slash") {
                        model.forgetMacPassword(hostID: hostID)
                    }
                }
                Button("Forget", systemImage: "trash", role: .destructive) {
                    forgetTarget = hostID
                }
                .menuDanger()
            }
        } label: {
            CardMenuLabel()
        }
        .buttonStyle(RailButtonStyle())
        .menuInk()
        .accessibilityLabel(Text(verbatim: "\(String(localized: "More connection options")), \(model.macName(hostID: hostID))"))
        .accessibilityIdentifier("connection-options-\(hostID)")
        .padding(16)
    }

    private func routeButton(_ title: String, systemImage: String, route: RouteIntent, hostID: String) -> some View {
        Button {
            model.openMac(hostID: hostID, by: route)
        } label: {
            Label(title, systemImage: systemImage)
        }
        .disabled(!model.offersRoute(route, hostID: hostID) || model.isBusy)
    }

    /// Drawn whatever the Mac's state: dropping it for a Mac with no address on file hid it in exactly the state the feature exists for. Switched off, it keeps its name and says why under it.
    private func wakeButton(_ hostID: String, reach: SessionModel.Reachability) -> some View {
        let offer = WakeOffer(hasAddress: !(model.hostMACAddresses[hostID]?.isEmpty ?? true), isReachable: reach.isReachable)
        return Button {
            model.wakeHost(id: hostID)
        } label: {
            // "on LAN" is in the name because the packet is a broadcast that never leaves the network; a Mac the relay sees is usually elsewhere.
            Label(String(localized: "Wake Mac on LAN"), systemImage: "power")
            switch offer {
            case .offered: EmptyView()
            case .noAddressYet: Text("Connect to this Mac once first")
            case .alreadyAwake: Text("This Mac is already awake")
            }
        }
        .disabled(offer != .offered)
    }
}
