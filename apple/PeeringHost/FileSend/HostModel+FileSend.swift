import AppKit
import PeeringKit
import RemoteCore

extension HostModel {
    /// Where a send began, for analytics.
    enum FileSendOrigin: String {
        case drop, menu, service
    }

    /// One phone uses the Mac at a time, so the newest connection is the one sent to.
    var fileSendAvailability: FileSendAvailability {
        FileSendAvailability(phone: connectedClients.last.map {
            FileSendAvailability.Phone(name: $0.name, acceptsFileOffers: $0.acceptsFileOffers)
        })
    }

    /// The one door for the menu bar drop, the menu's chooser and the Finder service: the phone is offered each file and fetches it once the person accepts.
    func sendToPhone(_ urls: [URL], via origin: FileSendOrigin) async {
        let items = await Task.detached { urls.map(Self.sendItem) }.value
        let plan = FileSendPlan(items: items)
        let outcome = FileSendOutcome(availability: fileSendAvailability, plan: plan)
        if outcome.sendsOffers { server?.offerFiles(plan.offers) }
        showFileSendOutcome(outcome)
        recordFileSend(outcome)
        Analytics.filesSent(via: origin.rawValue, sent: outcome.sendsOffers ? plan.offers.count : 0, refused: plan.refusals.count)
    }

    func chooseFilesToSend() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.prompt = String(localized: "Send")
        panel.message = String(localized: "Choose what to send to your iPhone.")
        // An accessory app is not active when its menu is used, and an inactive app's panel opens behind the window in front.
        NSApp.activate(ignoringOtherApps: true)
        panel.begin { [weak self] response in
            guard response == .OK, let self else { return }
            let urls = panel.urls
            Task { await self.sendToPhone(urls, via: .menu) }
        }
    }

    private nonisolated static func sendItem(at url: URL) -> FileSendPlan.Item {
        let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey])
        let isFolder = values?.isDirectory ?? false
        return FileSendPlan.Item(
            path: url.standardizedFileURL.path,
            isFolder: isFolder,
            byteCount: values?.fileSize.map(Int64.init),
            isReadable: FileManager.default.isReadableFile(atPath: url.path)
        )
    }

    private func recordFileSend(_ outcome: FileSendOutcome) {
        switch outcome {
        case .sent(let names, let phoneName, let refusals):
            record("Offered \(names.count) item(s) to \(phoneName)")
            if !refusals.isEmpty { record("\(refusals.count) item(s) could not be sent", level: .warning) }
        case .noPhone:
            record("Nothing was sent: no iPhone is connected", level: .warning)
        case .phoneNeedsUpdate(let phoneName):
            record("Nothing was sent: \(phoneName) needs a newer Peering to receive files", level: .warning)
        case .refused(let refusals):
            record("Nothing was sent: \(refusals.count) item(s) could not be sent", level: .warning)
        }
    }
}
