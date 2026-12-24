import PeeringKit
import SwiftUI
import UIKit

/// The shell's cursor, blinking over its output: what is typed goes straight into the shell, so this is the only sign of where it lands.
struct TerminalCursor: View {
    let cursor: (linesFromEnd: Int, column: Int)
    let fontSize: CGFloat
    /// The padding around the text this lies over.
    let inset: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let font = UIFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        let advance = ("M" as NSString).size(withAttributes: [.font: font]).width
        TimelineView(.periodic(from: .now, by: 0.55)) { timeline in
            let isLit = reduceMotion || Int(timeline.date.timeIntervalSinceReferenceDate / 0.55).isMultiple(of: 2)
            Rectangle()
                .fill(ColorPalette.ink.opacity(isLit ? 0.65 : 0))
                .frame(width: advance, height: font.lineHeight)
        }
        // From the bottom, so a long history cannot add up rounding. The rendered text ends in a newline, hence the extra line.
        .offset(
            x: inset + CGFloat(cursor.column) * advance,
            y: -(inset + CGFloat(cursor.linesFromEnd + 1) * font.lineHeight)
        )
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
