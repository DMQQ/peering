import SwiftUI

/// ``Controls/picker`` as a ``SettingsValueRow``, so the picked value drops under the name at the accessibility text sizes.
struct SettingsPickerRow<Value: Hashable, Options: View>: View {
    private let title: String
    private let systemImage: String
    @Binding private var selection: Value
    private let options: Options

    init(_ title: String, systemImage: String, selection: Binding<Value>, @ViewBuilder options: () -> Options) {
        self.title = title
        self.systemImage = systemImage
        _selection = selection
        self.options = options()
    }

    var body: some View {
        SettingsValueRow(title, systemImage: systemImage) {
            Picker(title, selection: $selection) { options }
                .pickerStyle(.menu)
                .labelsHidden()
                .tint(.white.opacity(0.72))
                .font(.subheadline)
        }
    }
}

#if DEBUG
#Preview("Frame rate") {
    @Previewable @State var rate = 60
    SettingsPickerRow("Frame rate", systemImage: "speedometer", selection: $rate) {
        Text(verbatim: "30 fps").tag(30)
        Text(verbatim: "60 fps").tag(60)
    }
    .padding()
    .background(ColorPalette.backdrop)
}
#endif
