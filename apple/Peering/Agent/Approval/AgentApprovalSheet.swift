import PeeringKit
import RemoteCore
import SwiftUI

struct AgentApprovalSheet: View {
    let approval: AgentApproval
    let answer: (AgentApprovalDecision) -> Void
    /// Approves a plan; `true` also lets edits through unasked for the rest of the turn.
    var approvePlan: ((Bool) -> Void)?
    /// Set where the request stands under the transcript and has no sheet to drag away: it closes the card and leaves the request waiting in the chat.
    var setAside: (() -> Void)?

    private var call: AgentToolCall { approval.call }

    private var questions: [AgentQuestion] { call.questions ?? [] }

    private var current: AgentQuestion? { questions.indices.contains(step) ? questions[step] : nil }

    private var options: [AgentToolOption] { current?.options ?? [] }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var height: CGFloat = 340
    @State private var answersHeight: CGFloat = 0
    @State private var step = 0
    @State private var picked: [String] = []

    var body: some View {
        if let setAside { inline(setAside) } else { sheet }
    }

    /// Yes or no, or a plan's three answers: few enough to stay under the words. A list of choices scrolls with its question.
    private var answersStayInView: Bool { options.isEmpty }

    private var sheet: some View {
        VStack(spacing: 0) {
            // Measured inside a scroll view: in a plain stack the content was squeezed to the sheet's height first, so a long question was cut off.
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    request
                    if !answersStayInView { answers }
                }
                .padding([.horizontal, .top], 20)
                .padding(.bottom, answersStayInView ? 16 : 20)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            // Outside the scroll view: at the largest text sizes the words alone fill the sheet, and Allow and Deny below them could only be reached by scrolling.
            if answersStayInView {
                answers
                    .padding([.horizontal, .bottom], 20)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { answersHeight = $0 }
            }
        }
        // Measured rather than `.fitted`, which left a screen-tall sheet with the system's tint around the content.
        .presentationDetents([.height(height + (answersStayInView ? answersHeight : 0)), .large])
        .formSheetBackground()
    }

    /// As tall as a sideways phone can spare under a transcript that still has to show what is being asked about.
    private static let inlineHeight: CGFloat = 176

    /// Yes or no goes beside the words, which keeps the card low; a list of choices or a plan stays under them and scrolls.
    private func inline(_ setAside: @escaping () -> Void) -> some View {
        let answersBeside = options.isEmpty && !isPlan
        return HStack(alignment: .top, spacing: 12) {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    header
                    request
                    if !answersBeside { answers }
                }
                .padding(.vertical, 12)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            VStack(alignment: .trailing, spacing: 8) {
                Button(action: setAside) {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(ColorPalette.onGlassSecondary)
                        .frame(width: 30, height: 30)
                        .background(Self.quietFill, in: Circle())
                        .fingerTarget()
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "Close"))
                .accessibilityIdentifier("approval.setAside")
                if answersBeside {
                    side(String(localized: "Allow"), filled: true) { answer(.allow) }
                    side(String(localized: "Deny"), filled: false) { answer(.deny) }
                }
            }
            .frame(width: answersBeside ? 112 : nil)
            .padding(.vertical, 12)
        }
        .padding(.horizontal, 14)
        // Never lower than the column of buttons, which does not scroll.
        .frame(maxHeight: min(max(height, answersBeside ? 162 : 0), Self.inlineHeight))
    }

    @ViewBuilder
    private var request: some View {
        if let detail = current?.question ?? call.detail ?? approval.reason, !detail.isEmpty {
            Text(detail)
                .scaledFont(size: 13, design: .monospaced, relativeTo: .footnote)
                .foregroundStyle(.white.opacity(0.85))
                .lineSpacing(2)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityIdentifier("approval.command")
        }
        if let why = reasonUnderCommand {
            Text(why)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.55))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("approval.reason")
        }
    }

    @ViewBuilder
    private var answers: some View {
        if isPlan, let approvePlan {
            planButtons(approvePlan)
        } else if options.isEmpty {
            pair {
                side(String(localized: "Deny"), filled: false) { answer(.deny) }
            } primary: {
                side(String(localized: "Allow"), filled: true) { answer(.allow) }
            }
        } else {
            VStack(spacing: 8) {
                ForEach(options, id: \.label) { option in
                    optionRow(option)
                }
                if step > 0 { backButton }
            }
        }
    }

    private var isPlan: Bool { call.name == "ExitPlanMode" }

    /// What can be tapped but is not the main answer: a step brighter than the block that only shows the request.
    private static let quietFill = ColorPalette.ink.opacity(0.12)

    private func planButtons(_ approvePlan: @escaping (Bool) -> Void) -> some View {
        VStack(spacing: 8) {
            pair {
                side(String(localized: "Keep planning"), filled: false) { answer(.deny) }
            } primary: {
                side(String(localized: "Approve plan"), filled: true) { approvePlan(false) }
                    .accessibilityIdentifier("approval.plan")
            }
            Button { approvePlan(true) } label: {
                Text("Approve and allow edits for this turn")
                    .scaledFont(size: 14, weight: .medium, relativeTo: .subheadline)
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("approval.planWithEdits")
            Text("Edits go through without asking until the turn ends. Commands still ask.")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.55))
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
        }
    }

    /// Side by side, the main answer under the thumb. At the accessibility sizes two words no longer fit one row, so they stack with the main answer first.
    @ViewBuilder
    private func pair(@ViewBuilder quiet: () -> some View, @ViewBuilder primary: () -> some View) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: 8) {
                primary()
                quiet()
            }
        } else {
            HStack(spacing: 10) {
                quiet()
                primary()
            }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: options.isEmpty ? "hand.raised.fill" : "questionmark.bubble.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
                .frame(width: 30, height: 30)
                .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: current?.header ?? call.title)
                    .scaledFont(size: 16, weight: .semibold, relativeTo: .headline)
                    .foregroundStyle(.white)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 1)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
        }
    }

    /// The CLI's reason for asking, shown only when the block above is the command and not the reason itself.
    private var reasonUnderCommand: String? {
        guard current == nil, call.detail?.isEmpty == false, let reason = approval.reason, !reason.isEmpty else { return nil }
        return reason
    }

    private var subtitle: LocalizedStringKey {
        if isPlan { return "Has a plan for you to approve" }
        if options.isEmpty { return "Wants to run on your Mac" }
        if questions.count > 1 { return "Question \(step + 1) of \(questions.count)" }
        return "Asks a question"
    }

    private var backButton: some View {
        Button {
            withAnimation(.snappy) {
                step -= 1
                picked.removeLast()
            }
        } label: {
            Text("Back")
                .scaledFont(size: 14, weight: .medium, relativeTo: .subheadline)
                .foregroundStyle(.white.opacity(0.6))
                .frame(maxWidth: .infinity, minHeight: 40)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("approval.back")
    }

    private func choose(_ label: String) {
        let answers = picked + [label]
        if answers.count == questions.count {
            answer(.choose(answers))
        } else {
            withAnimation(.snappy) {
                picked = answers
                step += 1
            }
        }
    }

    private func side(_ label: String, filled: Bool, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Text(label)
                .scaledFont(size: 15, weight: .semibold, relativeTo: .subheadline)
                .multilineTextAlignment(.center)
                .foregroundStyle(filled ? ColorPalette.onInk : .white)
                .padding(8)
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(filled ? ColorPalette.ink : Self.quietFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func optionRow(_ option: AgentToolOption) -> some View {
        Button {
            choose(option.label)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(option.label)
                        .scaledFont(size: 15, weight: .medium, relativeTo: .subheadline)
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.leading)
                    if let detail = option.detail, !detail.isEmpty {
                        Text(detail)
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.55))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 6)
                Image(systemName: step == questions.count - 1 ? "checkmark" : "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Self.quietFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("approval.option.\(option.label)")
    }
}
