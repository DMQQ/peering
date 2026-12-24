import SwiftUI

/// One reading on the card: a glyph and a value, which may be a clock time. The label is for VoiceOver.
struct ActivityFact: Identifiable {
    enum Value {
        case text(String)
        case since(Date)
    }

    let id: String
    let symbol: String
    let label: String
    let value: Value
}

struct FactChip: View {
    let fact: ActivityFact
    let fill: Color

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: fact.symbol)
            valueText
        }
        // The size of the button beside them: smaller, on a Lock Screen, they were not readable.
        .font(.system(size: 15, weight: .bold, design: .rounded))
        .foregroundStyle(ActivityPaint.ink)
        .lineLimit(1)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .widgetGlass(fill, in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: fact.label))
        .accessibilityValue(valueText)
    }

    private var valueText: Text {
        switch fact.value {
        case .text(let text): Text(text)
        case .since(let date): Text(date, style: .time)
        }
    }
}
