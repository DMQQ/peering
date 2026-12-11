import Foundation

extension HostModel {
    /// Started once and never stopped: an app that is not hosting is still one somebody may ask about.
    func startResourceSampling() {
        Task { @MainActor [weak self] in
            var tick = 0
            while !Task.isCancelled {
                guard let self else { return }
                if tick % 10 == 0 { resources.sample(bytesSent: streamedBytes ?? 0) }
                // Only the datagram lane needs this: a QUIC session says when its path changes (``noteDirectPath()``).
                noteDirectPath()
                tick += 1
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    /// The one writer of ``directPathKind``, so the badge, the Live Activity and the session's end event read the same answer.
    func noteDirectPath() {
        let kind = coordinator?.directPathKind
        guard kind != directPathKind else { return }
        directPathKind = kind
        server?.directPathChanged(kind)
    }
}
