import SwiftUI

/// What the terminal shows while the shell is starting, drawn as a prompt with a blinking cursor so it cannot be mistaken for a dead shell.
/// A timeline, not `repeatForever`, which a re-layout cancels. Shared by the SSH terminal.
struct TerminalStarting: View {
    static let tick: TimeInterval = 0.12
    var title = String(localized: "Starting login shell")

    var body: some View {
        TimelineView(.periodic(from: .now, by: Self.tick)) { context in
            let elapsed = context.date.timeIntervalSinceReferenceDate
            let caretIsOn = elapsed.truncatingRemainder(dividingBy: 1.0) < 0.62
            let dots = Int(elapsed.truncatingRemainder(dividingBy: 1.2) / 0.4) + 1

            VStack(spacing: 13) {
                HStack(spacing: 7) {
                    Text("❯")
                        .foregroundStyle(ColorPalette.accent)
                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                        .fill(ColorPalette.ink)
                        .frame(width: 9, height: 16)
                        .opacity(caretIsOn ? 1 : 0)
                }

                HStack(spacing: 0) {
                    Text(title)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(String(repeating: ".", count: dots))
                        .frame(width: 22, alignment: .leading)
                }
            }
            .font(.system(size: 13, design: .monospaced))
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
    }
}

#if DEBUG
#Preview("Starting shell", traits: .sizeThatFitsLayout) {
    TerminalStarting()
        .padding(16)
        .background(ColorPalette.backdrop)
}
#endif
