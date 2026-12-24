import AppKit
import PeeringKit
import RemoteCore
import SwiftUI

extension HostMenuBarContent {
    var footer: some View {
        VStack(spacing: 0) {
            Divider().padding(.bottom, 6)
            MenuRow(title: "Open Peering", symbol: "macwindow") { openMainWindow() }
            MenuRow(title: "Report an issue", symbol: "exclamationmark.bubble") {
                dismissMenuBar()
                NSWorkspace.shared.open(HostStatusView.reportURL)
            }
            MenuRow(title: "Quit Peering", symbol: "power", shortcut: "⌘Q") {
                model.stop()
                NSApp.terminate(nil)
            }
            .keyboardShortcut("q")
        }
    }

    func card<Content: View>(title: String? = nil, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title {
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.secondary)
                    .accessibilityAddTraits(.isHeader)
            }
            content()
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .hostPanel()
    }

    func switchRow(_ title: String, symbol: String, isOn: Binding<Bool>, note: String?) -> some View {
        HStack(alignment: .top, spacing: 9) {
            rowIcon(symbol, lit: isOn.wrappedValue)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12))
                    .foregroundStyle(Color.primary)
                if let note {
                    Text(note)
                        .font(.caption2)
                        .foregroundStyle(Color.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.top, 5)
            Spacer(minLength: 0)
            Toggle(title, isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
                .padding(.top, 4)
        }
    }

    func rowIcon(_ symbol: String, lit: Bool = false) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(lit ? Color.primary : Color.secondary)
            .frame(width: 26, height: 26)
            .background(Color.primary.opacity(lit ? 0.14 : 0.07), in: Circle())
            .animation(HostMotion.state, value: lit)
    }

    func openMainWindow() {
        dismissMenuBar()
        MainWindowOpener.show()
    }
}

/// A full width, labelled row that lights under the pointer, as a menu item does.
private struct MenuRow: View {
    let title: LocalizedStringKey
    let symbol: String
    var shortcut: String?
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .medium))
                    .frame(width: 18)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.system(size: 13))
                Spacer(minLength: 0)
                if let shortcut {
                    Text(verbatim: shortcut)
                        .font(.system(size: 12))
                        .foregroundStyle(Color.secondary)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(isHovering ? Color.accentColor : .clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .foregroundStyle(isHovering ? Color.white : Color.primary)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .animation(HostMotion.hover, value: isHovering)
        .onHover { isHovering = $0 }
    }
}
