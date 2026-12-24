import RemoteCore
import SwiftUI

/// A name, the modifiers and the key.
struct ShortcutEditorSheet: View {
    let add: (_ label: String, _ keyCode: UInt16, _ modifiers: Modifiers) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var label = ""
    @State private var keyCode: UInt16 = KeyChoice.all.first { $0.name == "A" }?.keyCode ?? 0
    @State private var modifiers: Modifiers = [.command]

    var body: some View {
        NavigationStack {
            Form {
                TextField(String(localized: "Name"), text: $label)
                Section {
                    modifier("⌘ Command", .command)
                    modifier("⇧ Shift", .shift)
                    modifier("⌥ Option", .option)
                    modifier("⌃ Control", .control)
                }
                Picker(String(localized: "Key"), selection: $keyCode) {
                    ForEach(KeyChoice.all) { Text(verbatim: $0.name).tag($0.keyCode) }
                }
            }
            .navigationTitle(String(localized: "New shortcut"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        let chord = KeyChoice.chord(keyCode: keyCode, modifiers: modifiers)
                        add(label.isEmpty ? chord : label, keyCode, modifiers)
                        dismiss()
                    }
                }
            }
        }
    }

    private func modifier(_ title: String, _ value: Modifiers) -> some View {
        Toggle(isOn: Binding(
            get: { modifiers.contains(value) },
            set: { if $0 { modifiers.insert(value) } else { modifiers.remove(value) } }
        )) {
            Text(verbatim: title)
        }
    }
}
