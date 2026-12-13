import PeeringKit
import RemoteCore
import SwiftUI

extension SessionModel {
    func addCustomMacro(_ macro: Macro) {
        customMacros.append(macro)
        saveMacros()
    }

    func removeCustomMacro(at offsets: IndexSet) {
        customMacros.remove(atOffsets: offsets)
        saveMacros()
    }

    func moveCustomMacro(from source: IndexSet, to destination: Int) {
        customMacros.move(fromOffsets: source, toOffset: destination)
        saveMacros()
    }

    func saveMacros() {
        if let data = try? JSONEncoder().encode(customMacros) {
            UserDefaults.standard.set(data, forKey: PreferenceKeys.customMacros)
        }
    }

    /// The preview stops describing anything at Return: a bar still showing the old text claims the Mac holds what it already took.
    func run(_ macro: Macro) {
        Analytics.featureUsed(.macro)
        // ⌃ held turns the ⌘C chip into ⌃⌘C.
        press(keyCode: macro.keyCode, modifiers: macro.modifiers)
    }

    // MARK: - Custom macros

}
