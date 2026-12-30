import SwiftUI

/// An icon and a short word, on the capsules over the trackpad and the keyboard.
struct ChipLabel: View {
    let symbol: String
    let title: String

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: symbol).font(.system(size: 14, weight: .medium))
            Text(title).font(.footnote.weight(.medium)).lineLimit(1)
        }
    }
}
