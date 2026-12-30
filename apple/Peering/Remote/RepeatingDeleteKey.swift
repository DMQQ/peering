import SwiftUI

/// The keyboard's own delete key, on the bar: one press deletes one character, holding it keeps deleting as the system key does.
struct RepeatingDeleteKey: View {
    var large = false
    let deleteOnce: () -> Void

    var body: some View {
        let size = large ? CGSize(width: 54, height: 42) : CGSize(width: 40, height: 32)
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        RepeatingKey(label: String(localized: "Delete"), press: deleteOnce) { isDown in
            Image(systemName: "delete.left")
                .font(.system(size: large ? 18 : 14, weight: .semibold))
                .frame(minWidth: large ? size.width : 28, idealWidth: size.width, maxWidth: size.width, minHeight: size.height, maxHeight: size.height)
                .glassSurface(in: shape, interactive: true)
                .scaleEffect(isDown ? 0.86 : 1)
                .contentShape(shape)
        }
    }
}
