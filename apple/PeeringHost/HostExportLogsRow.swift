import AppKit
import PeeringKit
import SwiftUI
import UniformTypeIdentifiers

/// Saves the host's archived log and diagnostics to a file the user picks, for sending to whoever is debugging.
struct HostExportLogsRow: View {
    let model: HostModel

    @State private var failed = false

    var body: some View {
        Button {
            export()
        } label: {
            Label(failed ? String(localized: "Could not write the file") : String(localized: "Export logs"), systemImage: "square.and.arrow.up")
        }
        .controlSize(.large)
    }

    private func export() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Peering-host-logs.txt"
        panel.allowedContentTypes = [.plainText]
        guard panel.runModal() == .OK, let destination = panel.url else { return }
        do {
            let file = try DiagnosticLogArchiver.shared.exportFile(header: HostDiagnostics.text(model: model))
            try? FileManager.default.removeItem(at: destination)
            try FileManager.default.moveItem(at: file, to: destination)
            failed = false
        } catch {
            failed = true
        }
    }
}
