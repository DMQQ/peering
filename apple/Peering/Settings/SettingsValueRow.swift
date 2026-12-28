import SwiftUI

/// A settings row whose control is a value in words. Beside the name at the ordinary text sizes, under it at the accessibility sizes, where the two no longer fit on one line.
struct SettingsValueRow<Control: View>: View {
    private let title: String
    private let systemImage: String
    private let control: Control

    @Environment(\.dynamicTypeSize) private var typeSize

    init(_ title: String, systemImage: String, @ViewBuilder control: () -> Control) {
        self.title = title
        self.systemImage = systemImage
        self.control = control()
    }

    var body: some View {
        if typeSize.isAccessibilitySize {
            HStack(alignment: .top, spacing: 11) {
                Controls.icon(systemImage)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.subheadline.weight(.medium))
                        .fixedSize(horizontal: false, vertical: true)
                    control
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 2)
        } else {
            Controls.row(title, systemImage: systemImage) { control }
        }
    }
}

#if DEBUG
#Preview("Value beside the name") {
    SettingsValueRow("Mac screen size", systemImage: "textformat.size") {
        Text(verbatim: "Normal").foregroundStyle(.secondary)
    }
    .padding()
    .background(ColorPalette.backdrop)
}

#Preview("Value under the name, largest text") {
    SettingsValueRow("Mac screen size", systemImage: "textformat.size") {
        Text(verbatim: "Normal").foregroundStyle(.secondary)
    }
    .padding()
    .background(ColorPalette.backdrop)
    .dynamicTypeSize(.accessibility5)
}
#endif
