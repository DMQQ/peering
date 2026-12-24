import AppKit
import PeeringKit
import SwiftUI
import UniformTypeIdentifiers

/// Saves the host's archived log and diagnostics to a file the user picks, for sending to whoever is debugging.
struct HostExportLogsRow: View {
    let model: HostModel

    @State private var failed = false
    @State private var cleared = false

    var body: some View {
        // Not a stack: each button wraps on its own.
        Group {
            Button {
                export()
            } label: {
                Label(failed ? String(localized: "Could not write the file") : String(localized: "Export logs"), systemImage: "square.and.arrow.up")
            }
            Button {
                clear()
            } label: {
                Label(cleared ? String(localized: "Cleared") : String(localized: "Clear logs"), systemImage: "trash")
            }
        }
        .controlSize(.large)
    }

    private func clear() {
        do {
            try DiagnosticLogArchiver.shared.clear()
            cleared = true
            failed = false
        } catch {
            failed = true
        }
    }

    private func export() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Peering-host-logs.txt"
        panel.allowedContentTypes = [.plainText]
        guard panel.runModal() == .OK, let destination = panel.url else { return }
        let header = HostDiagnostics.text(model: model)
        Task {
            do {
                let file = try await DiagnosticLogArchiver.shared.exportFile(header: header)
                try? FileManager.default.removeItem(at: destination)
                try FileManager.default.moveItem(at: file, to: destination)
                failed = false
                cleared = false
            } catch {
                failed = true
            }
        }
    }
}
