import SwiftUI

/// A shortcut's keys with what they do underneath, in the shortcuts panel's key chip.
struct LabelledKeyFace: View {
    let keys: String
    let caption: String?

    var body: some View {
        VStack(spacing: 1) {
            Text(keys).font(.system(size: caption == nil ? 15 : 14, weight: .medium))
            if let caption {
                Text(caption)
                    .font(.system(size: 9, weight: .medium))
                    .opacity(0.7)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .padding(.horizontal, 8)
        .keyChip()
    }
}
