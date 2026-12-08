import PeeringKit
import RemoteCore
import SSHCore
import SwiftUI

extension TerminalScreen {
    var hairline: some View {
        Rectangle()
            .fill(Color.white.opacity(0.08))
            .frame(height: 1)
    }

    /// A `ZStack` rather than a `Group`, so the two states can cross-fade.
    func output(_ terminal: RemoteTerminal) -> some View {
        ZStack {
            if terminal.output.isEmpty, terminal.isRunning {
                TerminalStarting()
                    .transition(.opacity)
            } else {
                log(terminal)
                    .transition(.opacity)
            }
        }
        .animation(Motion.tap, value: terminal.output.isEmpty)
    }

    func log(_ terminal: RemoteTerminal) -> some View {
        ScrollViewReader { reader in
            // Two scroll views rather than one two-axis one: `scrollTo(anchor: .bottom)` on a two-axis view also walked the view rightward on every line.
            ScrollView(.vertical) {
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(coloured(terminal))
                        .font(.system(size: fontSize, design: .monospaced))
                        .textSelection(.enabled)
                        // Lines are not wrapped, so output lines up in columns.
                        .fixedSize(horizontal: true, vertical: false)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        .padding(12)
                }
                // A one-point view at the end of the text is the scroll target, not the text itself, whose width dragged the view sideways.
                Color.clear.frame(height: 1).id("terminal-end")
            }
            // Not `.defaultScrollAnchor(.bottom)`: it pins the anchor as content grows, so every redraw dragged the view down.
            .onScrollGeometryChange(for: Bool.self) { geometry in
                let fromBottom = geometry.contentSize.height
                    - (geometry.contentOffset.y + geometry.containerSize.height)
                return fromBottom <= Self.bottomSlack
            } action: { _, atBottom in
                stickToBottom = atBottom
            }
            // Dragging the history puts the keyboard away.
            .scrollDismissesKeyboard(.interactively)
            // Pressing the output focuses the field, since typing is what comes next; long press still selects.
            .onTapGesture { inputFocused = true }
            .onChange(of: terminal.output.count) { _, _ in
                guard stickToBottom else { return }
                reader.scrollTo("terminal-end", anchor: .bottom)
            }
            .task {
                reader.scrollTo("terminal-end", anchor: .bottom)
            }
            .background {
                // The Mac is told the terminal's size, measured on the log (not the key strip or input row), or shells run at the default 80x24.
                GeometryReader { geometry in
                    Color.clear.onChange(of: geometry.size, initial: true) { _, size in
                        applySize(size, to: terminal)
                    }
                }
            }
        }
    }

    /// Not zero: a scroll view rarely lands exactly on the edge.
    static let bottomSlack: CGFloat = 24

    /// Reported, not kept: rows only grow, which keeps the keyboard from resizing a terminal.
    func applySize(_ size: CGSize, to terminal: RemoteTerminal) {
        guard size.width > 0, size.height > 0 else { return }
        #if DEBUG
        TerminalTrace.write(["k": "apply", "w": size.width, "h": size.height, "font": fontSize, "c": TerminalMetrics.columns(forWidth: size.width, fontSize: fontSize), "r": TerminalMetrics.rows(forHeight: size.height, fontSize: fontSize)])
        #endif
        model.resizeTerminal(
            terminal.id,
            columns: TerminalMetrics.columns(forWidth: size.width, fontSize: fontSize),
            rows: TerminalMetrics.rows(forHeight: size.height, fontSize: fontSize)
        )
    }

    /// Rendered through ``TerminalScreen`` (not the line-based sanitizer) so cursor addressing and the shell's colours work.
    func coloured(_ terminal: RemoteTerminal) -> AttributedString {
        guard !terminal.output.isEmpty else {
            // Only reached by a terminal that stopped without printing; the running-and-empty case is ``TerminalStarting``.
            return AttributedString(terminal.isRunning ? String(localized: "Starting login shell…") : String(localized: "Nothing was printed."))
        }

        return TerminalPalette.attributed(terminal.screen.styled, fontSize: fontSize)
    }

    /// Only commands, not results: the PTY has no notion of where output ends. A tap fills the field rather than sending.
    func historyStrip(_ id: UUID) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.tertiary)
                ForEach(model.terminalHistory, id: \.self) { command in
                    Button {
                        self.command = command
                        inputFocused = true
                    } label: {
                        Text(command)
                            .font(.system(size: 11, design: .monospaced))
                            .lineLimit(1)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(Color.white.opacity(0.08), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(!(terminal?.isRunning ?? false))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
        }
        .background(Color.white.opacity(0.02))
        .overlay(alignment: .top) { hairline }
    }

    func input(_ terminal: RemoteTerminal) -> some View {
        HStack(spacing: 8) {
            InputCapsule {
                if !model.terminalHistory.isEmpty {
                    Button {
                        withAnimation(Motion.tap) { showsHistory.toggle() }
                    } label: {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(showsHistory ? ColorPalette.accent : Color.secondary)
                            .frame(width: 28, height: 36)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(showsHistory ? "Hide command history" : "Show command history")
                }

                TerminalCommandField(
                    text: $command,
                    isFocused: Binding(
                        get: { inputFocused },
                        set: { inputFocused = $0 }
                    ),
                    placeholder: terminal.isRunning ? String(localized: "Type a command") : String(localized: "Process exited"),
                    isEnabled: terminal.isRunning,
                    onSubmit: { submit(to: terminal.id) }
                )
                // A height, not a minimum: a `UITextField` has no intrinsic height SwiftUI holds, so `minHeight` grew the row to a 328pt band.
                .frame(height: TerminalCommandField.height)

                if TerminalAssistant.isAvailable, !command.isEmpty {
                    writeCommandKey
                }

                if inputFocused {
                    TerminalHideKeyboardKey()
                }
            }
            .animation(Motion.tap, value: inputFocused)

            // An empty line sends Return on its own, which is what the deck's Enter key was.
            InputSendButton(
                symbol: command.isEmpty ? "return" : "arrow.up",
                isEnabled: terminal.isRunning,
                label: command.isEmpty ? "Enter" : "Send"
            ) {
                if command.isEmpty { self.send("\r", to: terminal.id) } else { submit(to: terminal.id) }
            }
        }
        .inputBarMargins()
    }

    /// Turns what is in the field, read as plain words, into one command that replaces it. Never sends.
    private var writeCommandKey: some View {
        Button {
            let request = command
            Task {
                if let written = await TerminalAssistant.shared.command(forRequest: request, platform: model.hostPlatform), command == request {
                    command = written
                }
            }
        } label: {
            Group {
                if TerminalAssistant.shared.isWritingCommand {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "sparkle")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 28, height: 36)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(TerminalAssistant.shared.isWritingCommand)
        .accessibilityLabel(String(localized: "Write a command from these words"))
    }
}
