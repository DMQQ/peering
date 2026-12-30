import PeeringKit
import RemoteCore
import SwiftUI

extension HostStatusView {
    var overviewSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            statusHeader

            if model.connectedClients.isEmpty {
                AddPhoneView()
                FeatureStripView()
            } else {
                deviceList(of: model.connectedClients.map(\.id))
                if let cost = costText {
                    Text(cost)
                        .hostCaption(HostPalette.faint)
                        .monospacedDigit()
                        .padding(.horizontal, 4)
                }
            }

            sleepButton
        }
        .animation(HostMotion.state, value: model.connectedClients.isEmpty)
    }

    /// The one thing to read, and the switch for it.
    private var statusHeader: some View {
        HStack(spacing: 14) {
            Circle()
                .fill(statusColor)
                .frame(width: 10, height: 10)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(statusText)
                    .font(HostDisplayFont.display(20))
                    .contentTransition(.opacity)
                if !model.connectedClients.isEmpty {
                    Text(verbatim: "\(capturingTitle) · \(capturingDetail)")
                        .hostBody()
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)

            Button(model.status.isListening ? "Stop" : "Start", role: model.status.isListening ? .destructive : nil) {
                model.status.isListening ? model.stop() : model.start()
            }
            .buttonStyle(HostButtonStyle(isPrimary: !model.status.isListening, isLarge: true))
        }
        .padding(.horizontal, 4)
        .animation(HostMotion.state, value: model.status.isListening)
    }

    private var costText: String? {
        guard let rates = model.resources.rates else { return nil }
        return [
            String(localized: "\(HostResourceSampler.cpuPercent(rates)) CPU"),
            String(localized: "\(HostResourceSampler.networkText(rates.bytesPerSecond)) sent"),
        ].joined(separator: " · ")
    }

    private var sleepButton: some View {
        let isHeld = model.sleepPrevention.preventLidCloseSleep && !model.sleepPrevention.keepAwakeWithheld
        return Button {
            withAnimation(HostMotion.state) { section = .settings }
        } label: {
            Label(isHeld ? "Kept reachable" : "Sleeps on its own", systemImage: isHeld ? "bolt.fill" : "moon.zzz")
        }
        .buttonStyle(HostButtonStyle(isOn: isHeld))
        .help("Open Settings")
    }

    var capturingSource: CaptureSource? { model.capturingSource }

    var capturingIcon: String {
        switch capturingSource {
        case .display: return "display"
        case .application: return "macwindow.on.rectangle"
        case .window: return "macwindow"
        case .mosaic: return "rectangle.split.2x2"
        // Not display.slash: it does not exist in SF Symbols and a missing name draws nothing.
        case nil: return "rectangle.slash"
        }
    }

    var capturingTitle: String {
        if let title = model.capturingSourceTitle { return title }
        return model.connectedClients.isEmpty ? String(localized: "Nothing yet") : String(localized: "Choosing a screen…")
    }

    var capturingDetail: String {
        guard let capturingSource else {
            return model.connectedClients.isEmpty
                ? String(localized: "No device is connected.")
                : String(localized: "A device is connected but has not chosen what to show.")
        }
        switch capturingSource {
        case .display: return String(localized: "The whole screen, streaming live.")
        case .application: return String(localized: "One application, streaming live.")
        case .window: return String(localized: "One window, streaming live.")
        case .mosaic(let layout):
            return String(localized: "\(layout.tiles.count) windows, composited live.")
        }
    }
}
