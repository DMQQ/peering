import PeeringKit
import RemoteCore
import SwiftUI

enum AttachSource { case photos, files }

struct AgentComposer: View {
    @Binding var text: String
    @FocusState.Binding var isFocused: Bool
    let isWorking: Bool
    let canSend: Bool
    let send: () -> Void
    var attach: ((AttachSource) -> Void)?
    let stop: () -> Void
    let dictation: VoiceDictation
    let dictated: (String, Bool) -> Void

    /// While a turn runs, typing turns Stop into a send that queues.
    private var showsStop: Bool { isWorking && !canSend }

    var body: some View {
        ZStack {
            row
                .opacity(dictation.isActive ? 0 : 1)
                .allowsHitTesting(!dictation.isActive)
            switch dictation.state {
            case .listening:
                DictationOverlay(dictation: dictation, finish: { dictation.finish() }, cancel: { dictation.cancel() }, buttonSize: InputBar.height)
            case .denied, .unavailable:
                DictationNotice(denied: dictation.state == .denied) { dictation.dismissMessage() }
            case .idle:
                EmptyView()
            }
        }
        .animation(Motion.settle, value: dictation.state)
    }

    private var row: some View {
        let shape = RoundedRectangle(cornerRadius: InputBar.height / 2, style: .continuous)
        return HStack(alignment: .bottom, spacing: 8) {
            InputCapsule(alignment: .bottom) {
                if let attach {
                    Menu {
                        Button { attach(.photos) } label: { Label("Photo Library", systemImage: "photo.on.rectangle") }
                        Button { attach(.files) } label: { Label("Files", systemImage: "folder") }
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.85))
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    // A menu takes touches in its label's frame only, so ``fingerTarget()`` does nothing here: the frame is a finger's size and gives the space back.
                    .padding(.horizontal, -8)
                    .menuOrder(.fixed)
                    .disabled(isWorking)
                    .opacity(isWorking ? 0.4 : 1)
                    .accessibilityLabel("Attach a file")
                }

                TextField(isWorking ? "Queue a message…" : "Message", text: $text, axis: .vertical)
                    .scaledFont(size: 16)
                    .foregroundStyle(.white)
                    .lineLimit(1...6)
                    .focused($isFocused)
                    .padding(.vertical, 12)

                Button {
                    dictation.start(onFinish: dictated)
                } label: {
                    Image(systemName: "mic.fill")
                        .symbolEffect(.bounce, value: dictation.isActive)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                        .frame(width: 28, height: 44)
                        .fingerTarget()
                }
                // The default style keeps the drawing's own bounds for the touch.
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "Dictate", table: "Dictation"))
            }
            .runningEdge(isWorking, radius: InputBar.height / 2)
            .contentShape(shape)
            .onTapGesture { isFocused = true }
            .animation(Motion.tap, value: isFocused)

            InputSendButton(
                symbol: showsStop ? "stop.fill" : "arrow.up",
                isEnabled: showsStop || canSend,
                filled: !showsStop,
                label: showsStop ? "Stop" : (isWorking ? "Queue" : "Send")
            ) {
                showsStop ? stop() : send()
            }
        }
    }
}

#if DEBUG
#Preview("Empty, nothing to send") {
    @Previewable @State var text = ""
    @Previewable @FocusState var focused: Bool
    AgentComposer(
        text: $text, isFocused: $focused, isWorking: false, canSend: false,
        send: {}, attach: { _ in }, stop: {}, dictation: VoiceDictation(), dictated: { _, _ in }
    )
    .agentPreviewCanvas()
}

#Preview("Typed, ready to send") {
    @Previewable @State var text = "Add a test for an order at exactly $100."
    @Previewable @FocusState var focused: Bool
    AgentComposer(
        text: $text, isFocused: $focused, isWorking: false, canSend: true,
        send: {}, attach: { _ in }, stop: {}, dictation: VoiceDictation(), dictated: { _, _ in }
    )
    .agentPreviewCanvas()
}

#Preview("Working, nothing typed shows Stop") {
    @Previewable @State var text = ""
    @Previewable @FocusState var focused: Bool
    AgentComposer(
        text: $text, isFocused: $focused, isWorking: true, canSend: false,
        send: {}, stop: {}, dictation: VoiceDictation(), dictated: { _, _ in }
    )
    .agentPreviewCanvas()
}

#Preview("Working, typed text queues") {
    @Previewable @State var text = "Then run the linter too."
    @Previewable @FocusState var focused: Bool
    AgentComposer(
        text: $text, isFocused: $focused, isWorking: true, canSend: true,
        send: {}, stop: {}, dictation: VoiceDictation(), dictated: { _, _ in }
    )
    .agentPreviewCanvas()
}

#Preview("Several lines, focused") {
    @Previewable @State var text = "Two things. First, the discount should also apply to the receipt email.\nSecond, keep the old rate for orders placed before today."
    @Previewable @FocusState var focused: Bool
    AgentComposer(
        text: $text, isFocused: $focused, isWorking: false, canSend: true,
        send: {}, attach: { _ in }, stop: {}, dictation: VoiceDictation(), dictated: { _, _ in }
    )
    .agentPreviewCanvas()
    .onAppear { focused = true }
}
#endif
