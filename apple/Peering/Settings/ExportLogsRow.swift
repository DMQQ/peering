import SwiftUI
import PeeringKit

/// Writes the app's archived log and diagnostics to a file and offers it to the share sheet, for sending to whoever is debugging. A second row empties the archive so the next export starts fresh.
struct ExportLogsRow: View {
    let header: () -> String

    @State private var exported: URL?
    @State private var failed = false
    @State private var cleared = false
    @State private var confirmsClear = false
    @State private var exporting = false

    var body: some View {
        Group {
            exportRow
            Controls.divider
            clearRow
        }
        .sheet(isPresented: Binding(get: { exported != nil }, set: { if !$0 { exported = nil } })) {
            if let exported {
                ActivityView(url: exported).presentationDetents([.medium, .large])
            }
        }
    }

    private var exportRow: some View {
        Button {
            let header = header()
            exporting = true
            Task {
                defer { exporting = false }
                do {
                    exported = try await DiagnosticLogArchiver.shared.exportFile(header: header)
                    failed = false
                    cleared = false
                } catch {
                    failed = true
                }
            }
        } label: {
            Controls.row(String(localized: "Export logs"), systemImage: "square.and.arrow.up") {
                if exporting {
                    ProgressView().controlSize(.small)
                } else {
                    Text(failed ? String(localized: "Could not write the file") : "")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Color.secondary)
                }
            }
        }
        .buttonStyle(SettingsRowStyle())
        .foregroundStyle(ColorPalette.ink)
        .disabled(exporting)
    }

    private var clearRow: some View {
        Button { confirmsClear = true } label: {
            Controls.row(String(localized: "Clear logs"), systemImage: "trash") {
                Text(cleared ? String(localized: "Cleared") : "")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Color.secondary)
            }
        }
        .buttonStyle(SettingsRowStyle())
        .foregroundStyle(ColorPalette.ink)
        .confirmationDialog("Clear the logs?", isPresented: $confirmsClear, titleVisibility: .visible) {
            Button("Clear", role: .destructive) { clear() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The log kept on this device is deleted. If you are about to report a problem, export it first.")
        }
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
}

#if DEBUG
#Preview("Export and clear") {
    ExportLogsRow(header: { "Preview header" })
        .padding()
        .background(ColorPalette.backdrop)
}
#endif
