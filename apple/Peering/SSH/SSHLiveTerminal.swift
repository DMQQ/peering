import SSHCore
import SwiftUI

/// A terminal window that types the ssh command, then prints a line for each step of the dial as it is really reached.
struct SSHLiveTerminal: View {
    let command: String
    let stage: SSHConnectStage

    @State private var typed = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isCommandTyped: Bool { typed >= command.count }

    private var steps: [(step: SSHConnectStage, title: String)] {
        [
            (.reaching, String(localized: "Reaching the server")),
            (.signingIn, String(localized: "Signing in")),
            (.openingShell, String(localized: "Opening the shell")),
        ].filter { $0.0 <= stage }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            WindowDots()
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(verbatim: "$").foregroundStyle(.secondary)
                Text(verbatim: String(command.prefix(typed)))
                if !isCommandTyped { caret }
            }
            if isCommandTyped {
                ForEach(steps, id: \.step) { line in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(line.title)
                            .foregroundStyle(line.step < stage ? Color.secondary : ColorPalette.ink)
                        if line.step < stage {
                            Image(systemName: "checkmark")
                                .font(.footnote.weight(.bold))
                                .foregroundStyle(.green)
                                .accessibilityLabel(String(localized: "Done"))
                        } else {
                            caret
                        }
                    }
                    .transition(.opacity.combined(with: .offset(y: 6)))
                }
            }
            Spacer(minLength: 0)
        }
        .font(.system(size: 15, design: .monospaced))
        .foregroundStyle(ColorPalette.ink)
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .animation(reduceMotion ? nil : Motion.settle, value: stage)
        .animation(reduceMotion ? nil : Motion.settle, value: isCommandTyped)
        .accessibilityElement(children: .combine)
        .task(id: command) {
            guard !reduceMotion else { return typed = command.count }
            typed = 0
            // However long the address, the command is in within about half a second: the dial does not wait for it.
            let pause = Duration.milliseconds(500) / max(command.count, 1)
            while typed < command.count {
                try? await Task.sleep(for: pause)
                guard !Task.isCancelled else { return }
                typed += 1
            }
        }
    }

    private var caret: some View {
        TimelineView(.periodic(from: .now, by: 0.55)) { timeline in
            let isLit = reduceMotion || Int(timeline.date.timeIntervalSinceReferenceDate / 0.55).isMultiple(of: 2)
            Rectangle()
                .fill(ColorPalette.ink.opacity(isLit ? 0.7 : 0))
                .frame(width: 9, height: 18)
        }
        .accessibilityHidden(true)
    }
}
