import SwiftUI
import PeeringKit

/// Writes the app's archived log and diagnostics to a file and offers it to the share sheet, for sending to whoever is debugging.
struct ExportLogsRow: View {
    let header: () -> String

    @State private var exported: URL?
    @State private var failed = false

    var body: some View {
        Button {
            do {
                exported = try DiagnosticLogArchiver.shared.exportFile(header: header())
            } catch {
                failed = true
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
        .sheet(isPresented: Binding(get: { exported != nil }, set: { if !$0 { exported = nil } })) {
            if let exported {
                ActivityView(url: exported).presentationDetents([.medium, .large])
            }
        }
    }
}
