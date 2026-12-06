import SwiftUI

/// An agent's own plan under the card: how far along it is and the step it is on.
struct ActivityCardPlan {
    let done: Int
    let total: Int
    let stepNumber: Int?
    let step: String?
}

struct PlanBar: View {
    let plan: ActivityCardPlan
    var tone: ActivityTone?

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            PlanSegments(done: plan.done, total: plan.total, current: tone?.tint)
            HStack(spacing: 6) {
                if let number = plan.stepNumber {
                    Text("Step \(number) of \(plan.total)")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.85))
                }
                if let step = plan.step {
                    Text(step)
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.55))
                        .lineLimit(1)
                }
            }
        }
    }
}

/// Done steps bright, the one in hand half, the rest faint; a long plan is one bar.
struct PlanSegments: View {
    let done: Int
    let total: Int
    /// The step in hand takes the card's state colour when it has one, so a plan waiting on you reads as waiting.
    var current: Color?

    private func segment(_ index: Int) -> AnyShapeStyle {
        if index < done { return AnyShapeStyle(.white.opacity(0.85)) }
        if index == done { return current.map { AnyShapeStyle($0.opacity(0.9)) } ?? AnyShapeStyle(.white.opacity(0.4)) }
        return AnyShapeStyle(.white.opacity(0.14))
    }

    var body: some View {
        if total <= 14 {
            HStack(spacing: 4) {
                ForEach(0..<total, id: \.self) { index in
                    Capsule()
                        .fill(segment(index))
                        .frame(height: 5)
                }
            }
        } else {
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.14))
                    Capsule().fill(.white.opacity(0.85))
                        .frame(width: geometry.size.width * CGFloat(done) / CGFloat(max(total, 1)))
                }
            }
            .frame(height: 4)
        }
    }
}
