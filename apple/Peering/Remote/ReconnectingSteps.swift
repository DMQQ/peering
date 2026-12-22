import PeeringKit
import SwiftUI

/// The reconnect's own steps, in words.
struct ReconnectingSteps: View {
    let checklist: ReconnectChecklist
    let attempt: Int

    var body: some View {
        StepChecklist(rows: checklist.rows.map { StepChecklist.Row(title: title($0), state: $0.state) }, capacity: 5)
    }

    private func title(_ row: ReconnectChecklist.Row) -> String {
        switch row.step {
        case .linkLost: String(localized: "Connection lost")
        case .moveToRelay: String(localized: "Moving the session to Relay")
        case .waitForMac: String(localized: "Waiting for the Mac to answer")
        case .reachMac(let overRelay):
            switch (overRelay, row.state == .current && attempt > 1) {
            case (true?, true): String(localized: "Reaching the Mac over Relay, attempt \(attempt)")
            case (true?, false): String(localized: "Reaching the Mac over Relay")
            case (false?, true): String(localized: "Reaching the Mac on this network, attempt \(attempt)")
            case (false?, false): String(localized: "Reaching the Mac on this network")
            case (nil, true): String(localized: "Reaching the Mac, attempt \(attempt)")
            case (nil, false): String(localized: "Reaching the Mac")
            }
        case .secure: String(localized: "Securing the connection")
        case .resumePicture: String(localized: "Resuming the picture")
        }
    }
}
