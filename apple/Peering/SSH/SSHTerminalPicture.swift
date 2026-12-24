import SwiftUI

/// The server's picture, as a Mac's card shows its desktop: the last lines of its shell.
struct SSHTerminalPicture: View {
    let lines: [String]
    var isLocked = false
    var minHeight: CGFloat = 124

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            WindowDots()
            if isLocked {
                VStack(spacing: 10) {
                    Image(systemName: "lock")
                        .font(.system(size: 28, weight: .medium))
                    Text("Locked")
                        .font(.footnote)
                }
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                        Text(verbatim: line)
                            .lineLimit(1)
                    }
                }
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.white.opacity(0.75))
                Spacer(minLength: 0)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .topLeading)
        .background(Color.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityHidden(true)
    }
}
