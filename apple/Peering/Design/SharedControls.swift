import PeeringKit
import SwiftUI

/// The card-and-row vocabulary the app's settings-shaped screens are built from.
/// `row` takes a label and a control rather than a `Toggle` or `Picker`: split apart they are the same shape.
enum Controls {
    /// Not ``SectionLabel``: Settings headings label the rows under them, while these cards are named after objects.
    /// `isEmphasised` for the one section that waits on the person: brighter, never a hue.
    static func sectionLabel(_ title: String, systemImage: String, isEmphasised: Bool = false) -> some View {
        HStack(spacing: 7) {
            Image(systemName: systemImage)
                .font(.system(size: 11, weight: .semibold))
                .accessibilityHidden(true)
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .tracking(0.2)
        }
        .foregroundStyle(isEmphasised ? AnyShapeStyle(ColorPalette.ink) : AnyShapeStyle(.secondary))
    }

    /// Erased as a crash fix: with the label and footer outside the card the type nested one level deeper, and
    /// demangling Settings' controls section overflowed the main thread's stack (SIGSEGV in `decodeMangledType`).
    static func card<Content: View>(
        _ title: String,
        footer: String? = nil,
        @ViewBuilder content: () -> Content
    ) -> AnyView {
        // The label sits above the card and the footer below it, as in iOS Settings.
        AnyView(VStack(alignment: .leading, spacing: 8) {
            SectionLabel(title)
                .padding(.horizontal, 16)
            VStack(alignment: .leading, spacing: 12) {
                content()
                    .font(.subheadline)
            }
            .cardSurface()
            .frame(maxWidth: .infinity, alignment: .leading)
            if let footer {
                // Inline markdown, so a path in backticks reads as code and not as two stray ticks.
                Text((try? AttributedString(markdown: footer, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(footer))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 16)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading))
    }

    /// `stacksAtLargeText` is for a control that is a value in words: it drops under the name at the accessibility text sizes, where the two no longer fit on one line. A switch or a chevron stays beside it.
    static func row<Control: View>(
        _ title: String,
        systemImage: String,
        stacksAtLargeText: Bool = false,
        @ViewBuilder control: () -> Control
    ) -> some View {
        ControlsRow(title: title, systemImage: systemImage, stacksAtLargeText: stacksAtLargeText, control: control())
    }

    static func toggle(
        _ title: String,
        systemImage: String,
        isOn: Binding<Bool>
    ) -> some View {
        row(title, systemImage: systemImage) {
            // The title goes on the `Toggle` and is hidden, so the switch keeps a name to be read out.
            Toggle(title, isOn: isOn)
                .labelsHidden()
                .tint(ColorPalette.accent)
        }
    }

    /// The tint is what the value is printed in: left alone it is the accent, which here means "this is on".
    static func picker<Value: Hashable>(
        _ title: String,
        systemImage: String,
        selection: Binding<Value>,
        @ViewBuilder options: () -> some View
    ) -> some View {
        row(title, systemImage: systemImage, stacksAtLargeText: true) {
            Picker(title, selection: selection) { options() }
                .pickerStyle(.menu)
                .labelsHidden()
                .tint(.white.opacity(0.72))
                .font(.subheadline)
                // Past this a value broke over two lines and the system drew the second over the row below.
                .dynamicTypeSize(...DynamicTypeSize.largestOverPage)
        }
    }

    /// Hidden from VoiceOver, which would read the symbol's own name before the row's.
    static func icon(_ symbol: String, tint: Color = ColorPalette.ink) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: 28, height: 28)
            .background {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(tint.opacity(0.14))
            }
            .accessibilityHidden(true)
    }

    static var divider: some View {
        Divider().overlay(.white.opacity(0.07))
    }
}

/// A struct, not a stack built in ``Controls/row``: the text size is read from the environment.
private struct ControlsRow<Control: View>: View {
    let title: String
    let systemImage: String
    let stacksAtLargeText: Bool
    let control: Control

    @Environment(\.dynamicTypeSize) private var typeSize

    private var name: some View {
        Text(title)
            .font(.subheadline.weight(.medium))
            .fixedSize(horizontal: false, vertical: true)
    }

    var body: some View {
        if stacksAtLargeText, typeSize.isAccessibilitySize {
            stacked
        } else if stacksAtLargeText {
            // A menu picker offered only its share of the row breaks its value over two lines with room to spare, so it is given its full width wherever the name still fits beside it.
            ViewThatFits(in: .horizontal) {
                beside(name.lineLimit(1), control.fixedSize())
                if typeSize > .large { stacked } else { beside(name, control) }
            }
        } else {
            beside(name, control)
        }
    }

    private var stacked: some View {
        HStack(alignment: .top, spacing: 11) {
            Controls.icon(systemImage)
            VStack(alignment: .leading, spacing: 4) {
                name
                control
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 2)
    }

    private func beside(_ name: some View, _ control: some View) -> some View {
        HStack(spacing: 11) {
            Controls.icon(systemImage)
            name
            Spacer(minLength: 10)
            control
        }
        .padding(.vertical, 2)
    }
}

#if DEBUG
#Preview("Value beside the name") {
    Controls.row("Mac screen size", systemImage: "textformat.size", stacksAtLargeText: true) {
        Text(verbatim: "Normal").foregroundStyle(.secondary)
    }
    .padding()
    .background(ColorPalette.backdrop)
}

#Preview("Value under the name, largest text") {
    Controls.row("Mac screen size", systemImage: "textformat.size", stacksAtLargeText: true) {
        Text(verbatim: "Normal").foregroundStyle(.secondary)
    }
    .padding()
    .background(ColorPalette.backdrop)
    .dynamicTypeSize(.accessibility5)
}

#Preview("Picker, largest text") {
    @Previewable @State var rate = 60
    Controls.picker("Frame rate", systemImage: "speedometer", selection: $rate) {
        Text(verbatim: "30 fps").tag(30)
        Text(verbatim: "60 fps").tag(60)
    }
    .padding()
    .background(ColorPalette.backdrop)
    .dynamicTypeSize(.accessibility5)
}
#endif
