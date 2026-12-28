import Foundation
import PeeringKit
import RemoteCore
import os

extension TerminalSessionManager {
    private static let maximumRememberedFolders = 50

    /// Remembered because a crash leaves scratch files beside destinations only this process ever saw.
    func rememberStagingFolder(_ folder: URL) {
        let remembered = HostDefaults.standard.uploadFolders
        var folders = remembered.value
        guard !folders.contains(folder.path) else { return }
        folders.append(folder.path)
        remembered.set(Array(folders.suffix(Self.maximumRememberedFolders)))
    }

    /// At launch no transfer is in progress, so every scratch file in a remembered folder is an orphan.
    static func sweepStagingFilesAtLaunch() {
        let remembered = HostDefaults.standard.uploadFolders
        let folders = remembered.value
        remembered.remove()
        for folder in folders {
            let names = (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []
            for name in names where UploadWritePolicy.isStagingFile(named: name) {
                try? FileManager.default.removeItem(atPath: (folder as NSString).appendingPathComponent(name))
            }
        }
    }

    /// Scratch files are deleted, not dropped, or failed uploads litter the folder. On the write queue, so removal lands after any append still in flight.
    static func discard(_ abandoned: [PendingWrite]) {
        for pending in abandoned {
            writeIO.async { pending.discard() }
        }
    }

    /// A timer that exists only while a transfer does. The ledger picks the one caller that makes it, under the lock; it is made, started and cancelled outside it.
    func startIdleSweepIfNeeded() {
        guard lock.withLock({ uploads.sweepShouldStart() }) else { return }
        let timer = DispatchSource.makeTimerSource(queue: Self.writeIO)
        timer.schedule(deadline: .now() + 30, repeating: 30)
        timer.setEventHandler { [weak self] in self?.dropIdleWrites() }
        lock.withLock { idleSweepTimer = timer }
        // Started only once it is stored: the sweep that ends it takes it from there to cancel it.
        timer.resume()
    }

    private func dropIdleWrites() {
        let now = ProcessInfo.processInfo.systemUptime
        let (dropped, finished) = lock.withLock { () -> ([(key: WriteKey, transfer: PendingWrite)], DispatchSourceTimer?) in
            let dropped = uploads.dropIdle(now: now)
            guard uploads.sweepShouldEnd() else { return (dropped, nil) }
            defer { idleSweepTimer = nil }
            return (dropped, idleSweepTimer)
        }
        finished?.cancel()
        for (key, pending) in dropped {
            pending.discard()
            terminalLog.notice("dropped an idle upload of \(pending.path, privacy: .private)")
            send(
                .writeFailure(
                    sessionID: key.sessionID,
                    path: pending.path,
                    message: "That transfer stopped sending, so this Mac dropped it."
                ),
                to: pending.ownerClientID
            )
        }
    }
}
