import SwiftUI
import PeeringKit

/// Writes the app's archived log and diagnostics to a file and offers it to the share sheet, for sending to whoever is debugging. A second row empties the archive so the next export starts fresh.
struct ExportLogsRow: View {
    let header: () -> String

    @State private var exported: URL?
    @State private var failed = false
    @State private var cleared = false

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
            Task {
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
                Text(failed ? String(localized: "Could not write the file") : "")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Color.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RailButtonStyle(scale: 0.99))
        .foregroundStyle(ColorPalette.ink)
    }

    private var clearRow: some View {
        Button {
            do {
                try DiagnosticLogArchiver.shared.clear()
                cleared = true
                failed = false
            } catch {
                failed = true
            }
        } label: {
            Controls.row(String(localized: "Clear logs"), systemImage: "trash") {
                Text(cleared ? String(localized: "Cleared") : "")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Color.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RailButtonStyle(scale: 0.99))
        .foregroundStyle(ColorPalette.ink)
    }
}

#if DEBUG
#Preview("Export and clear") {
    ExportLogsRow(header: { "Preview header" })
        .padding()
        .background(ColorPalette.backdrop)
}
#endif
