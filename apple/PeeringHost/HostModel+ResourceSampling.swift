import Foundation

extension HostModel {
    /// Started once and never stopped: an app that is not hosting is still one somebody may ask about.
    func startResourceSampling() {
        Task { @MainActor [weak self] in
            var tick = 0
            while !Task.isCancelled {
                guard let self else { return }
                if tick % 10 == 0 { resources.sample(bytesSent: streamedBytes ?? 0) }
                let open = coordinator?.isDirectPathOpen ?? false
                let onLAN = open && coordinator?.isDirectPathOnLAN == true
                let onTailnet = open && coordinator?.isDirectPathOnTailnet == true
                if directPathOnTailnet != onTailnet { directPathOnTailnet = onTailnet }
                if directPathOpen != open || directPathOnLAN != onLAN {
                    directPathOpen = open
                    directPathOnLAN = onLAN
                    server?.directPathChanged(open, onLAN: onLAN)
                }
                tick += 1
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }
}
