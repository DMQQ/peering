import SwiftUI

/// One reading on the card: a small glyph and label over a value, which may be a live clock.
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

struct FactTile: View {
    let fact: ActivityFact

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Label(fact.label, systemImage: fact.symbol)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white.opacity(0.6))
                .lineLimit(1)
            valueText
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white.opacity(0.92))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(.white.opacity(0.14), lineWidth: 1)
        }
    }

    @ViewBuilder
    private var valueText: some View {
        switch fact.value {
        case .text(let text): Text(text)
        case .since(let date): Text(date, style: .time)
        }
    }
}
