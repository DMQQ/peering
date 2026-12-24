import Foundation
import RemoteCore
import SSHCore

extension SSHModel {
    private static let previewsKey = "Peering.sshPreviews"

    static func loadPreviews() -> [String: [String]] {
        UserDefaults.standard.dictionary(forKey: previewsKey) as? [String: [String]] ?? [:]
    }

    func preview(of host: SSHHost) -> [String] {
        previews[host.id.uuidString] ?? ["$ ssh \(host.detail)"]
    }

    /// Kept in plain text on the phone, so never for a server behind a lock.
    func savePreview(of terminal: SSHTerminal) {
        let host = savedHost(for: terminal) ?? terminal.host
        guard !host.lock.isLocked else { return forgetPreview(of: host) }
        let lines = SSHScreenTail.lines(from: terminal.styled.map(\.text))
        guard !lines.isEmpty else { return }
        previews[host.id.uuidString] = lines
        UserDefaults.standard.set(previews, forKey: Self.previewsKey)
    }

    func forgetPreview(of host: SSHHost) {
        guard previews.removeValue(forKey: host.id.uuidString) != nil else { return }
        UserDefaults.standard.set(previews, forKey: Self.previewsKey)
    }
}
