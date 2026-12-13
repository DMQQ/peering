import Foundation
import PeeringKit

/// The menu bar's sentences for sending files: what a send came to, and what the row says before one.
enum FileSendText {
    static func outcome(_ outcome: FileSendOutcome) -> String {
        switch outcome {
        case .sent(let names, let phoneName, let refusals):
            let sent = names.count == 1
                ? String(localized: "Sent \u{201C}\(names[0])\u{201D} to \(phoneName). Open Peering there to save it.")
                : String(localized: "Sent \(names.count) items to \(phoneName). Open Peering there to save them.")
            guard !refusals.isEmpty else { return sent }
            return sent + " " + refused(refusals)
        case .noPhone:
            return String(localized: "Connect your iPhone to Peering to send it files.")
        case .phoneNeedsUpdate(let phoneName):
            return needsUpdate(phoneName)
        case .refused(let refusals):
            return refused(refusals)
        }
    }

    static func needsUpdate(_ phoneName: String) -> String {
        String(localized: "Update Peering on \(phoneName) to send it files.")
    }

    /// One refusal is named with its reason; several are counted.
    private static func refused(_ refusals: [FileSendPlan.Refusal]) -> String {
        guard refusals.count == 1, let refusal = refusals.first else {
            return String(localized: "\(refusals.count) items could not be sent.")
        }
        switch refusal {
        case .tooLarge(let name):
            return String(localized: "\u{201C}\(name)\u{201D} is larger than 512 MB, so it was not sent.")
        case .unreadable(let name):
            return String(localized: "Peering cannot read \u{201C}\(name)\u{201D}, so it was not sent.")
        }
    }
}
