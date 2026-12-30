import Foundation
import PeeringKit
import RemoteCore
import UIKit
import UniformTypeIdentifiers
import os

private let clipboardLog = Logger(subsystem: "pl.dmq.peering", category: "clipboard")

enum ClipboardPushResult: Equatable {
    case sent
    case imageTooLarge(bytes: Int)
    case textTooLarge(bytes: Int)
    case failed
}

extension SessionModel {

    // MARK: - Clipboard

    func pullClipboard() {
        Analytics.featureUsed(.clipboardPull)
        guard phase == .ready else { return }
        clipboardPulling = true
        session?.send(.requestClipboard)
    }

    /// A picture is not sent to a Mac that has not said it can take one: an unknown command is a decode failure mid-session, so the picture would cost the session. Text goes instead.
    /// A picture over `maxImageBytes` is refused, not truncated, and the caller is told its size; the text is not sent in its place.
    @discardableResult
    func pushClipboard() -> ClipboardPushResult {
        Analytics.featureUsed(.clipboardPush)
        guard phase == .ready else { return .failed }
        let board = UIPasteboard.general

        if let png = clipboardImage(from: board) {
            guard png.count <= ClipboardLimits.maxImageBytes else { return .imageTooLarge(bytes: png.count) }
            guard session?.pushClipboardImage(png) == true else { return .failed }
            hostClipboard = .image(png)
            return .sent
        }
        guard let text = board.string else { return .failed }
        if case .tooLong(let bytes, _) = ControlTextPolicy.verdict(forClipboardOrPrompt: text) {
            return .textTooLarge(bytes: bytes)
        }
        let isSecret = concealedClipboard.holds(text)
        if !isSecret { knownPhoneClipboard = (board.changeCount, text) }
        session?.send(.pushClipboard(text: text))
        hostClipboard = isSecret ? .text(text).markedConcealed() : .text(text)
        return .sent
    }

    /// The Mac writes its pasteboard before the next command, so the keystroke cannot paste the old contents.
    @discardableResult
    func pushClipboardAndPaste() -> ClipboardPushResult {
        Analytics.featureUsed(.clipboardPushAndPaste)
        let result = pushClipboard()
        guard result == .sent else { return result }
        // Exactly ⌘V: a latched Shift would make it Paste and Match Style.
        send(KeyTap.exactly(keyCode: MacKeyCode.v, modifiers: [.command]))
        return result
    }

    /// Uses the bytes the pasteboard already has: `UIPasteboard.image` plus `pngData()` would decode and re-encode on the main thread. `NSItemProvider` types are the fallback for a photograph held as data.
    private func clipboardImage(from board: UIPasteboard) -> Data? {
        if let png = board.data(forPasteboardType: "public.png") { return png }
        return board.image?.pngData()
    }

    /// The size is checked again here as a backstop against a Mac that sends more than it promised; it is the same figure as the Mac's so it never rejects a payload the Mac considered legal.
    func copyHostClipboard() {
        Analytics.featureUsed(.clipboardCopyHost)
        guard let payload = hostClipboard else { return }
        if payload.isConcealed { return copySecret(payload) }
        switch payload.kind {
        case .text:
            guard let text = payload.text, !text.isEmpty else { return }
            UIPasteboard.general.string = text
            knownPhoneClipboard = (UIPasteboard.general.changeCount, text)
        case .image:
            guard let png = payload.carriedImage, let image = UIImage(data: png) else { return }
            UIPasteboard.general.image = image
        }
    }

    /// Kept to this phone: Universal Clipboard would hand it to the person's other devices without its mark.
    private func copySecret(_ payload: ClipboardPayload) {
        let item: [String: Any]
        if let png = payload.carriedImage {
            item = [UTType.png.identifier: png]
        } else if let text = payload.text, !text.isEmpty {
            item = [UTType.utf8PlainText.identifier: text]
        } else {
            return
        }
        UIPasteboard.general.setItems([item], options: [.localOnly: true])
        concealedPhoneClipboard = UIPasteboard.general.changeCount
    }

    // MARK: - Clipboard history

    private static let clipboardHistoryFile = ClipboardHistoryFile()

    /// Files a payload the Mac sent and answers with it as it is to be shown.
    func clipboardArrived(_ payload: ClipboardPayload) -> ClipboardPayload {
        let payload = concealedClipboard.received(payload)
        openClipboardHistory()
        let before = clipboardHistory
        clipboardHistory.received(payload, at: Date())
        if clipboardHistory != before { persistClipboardHistory() }
        return payload
    }

    /// Tried again at each use: the file cannot be read while the phone is locked.
    func openClipboardHistory() {
        guard !clipboardHistoryIsLoaded else { return }
        do {
            clipboardHistory.add(older: try Self.clipboardHistoryFile.load())
            clipboardHistoryIsLoaded = true
        } catch {
            clipboardLog.error("The clipboard history could not be opened: \((error as NSError).code)")
        }
    }

    /// At launch rather than when the panel is first opened, so an older build's copy does not stay in the preferences.
    func moveOldClipboardHistory() {
        if Self.clipboardHistoryFile.hasOldHistory { openClipboardHistory() }
    }

    func removeClipboardEntry(_ id: UUID) {
        clipboardHistory.remove(id)
        persistClipboardHistory()
    }

    func clearClipboardHistory() {
        Analytics.featureUsed(.clipboardHistoryCleared)
        clipboardHistory.clear()
        persistClipboardHistory()
    }

    func copyToPhone(_ entry: ClipboardHistoryEntry) {
        Analytics.featureUsed(.clipboardCopyToPhone)
        UIPasteboard.general.string = entry.text
        knownPhoneClipboard = (UIPasteboard.general.changeCount, entry.text)
        clipboardHistoryCount += 1
    }

    func pushToMac(_ entry: ClipboardHistoryEntry) {
        Analytics.featureUsed(.clipboardPushToMac)
        guard phase == .ready, ControlTextPolicy.verdict(forClipboardOrPrompt: entry.text) == .fits else { return }
        session?.send(.pushClipboard(text: entry.text))
        hostClipboard = .text(entry.text)
    }

    private func persistClipboardHistory() {
        clipboardHistoryCount += 1
        guard clipboardHistoryIsLoaded else { return }
        do {
            try Self.clipboardHistoryFile.save(clipboardHistory.entries)
        } catch {
            clipboardLog.error("The clipboard history was not saved: \((error as NSError).code)")
        }
    }
}
