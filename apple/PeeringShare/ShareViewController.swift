import UIKit
import UniformTypeIdentifiers
import UserNotifications

/// The share sheet's "Peering": copies what was shared into the App Group and opens the app, which holds the connection to the Mac. An extension has too little memory and time to dial and stream a file itself.
final class ShareViewController: UIViewController {
    /// The folder the app reads, ``SharedInbox`` in the app target. Keep the two names the same.
    private static let groupID = "group.pl.dmq.peering"
    private static let inboxName = "ShareInbox"
    /// The most one share stages, the same count the activation rule in Info.plist allows.
    private static let itemLimit = 50

    private let spinner = UIActivityIndicatorView(style: .medium)
    private let message = UILabel()
    private let doneButton = UIButton(type: .system)
    /// Set while Done still has the staged files to hand over, so what was left out is read first.
    private var countAwaitingDone: Int?

    override func viewDidLoad() {
        super.viewDidLoad()
        overrideUserInterfaceStyle = .dark
        view.backgroundColor = UIColor(white: 0.07, alpha: 1)
        layout()
        spinner.startAnimating()
        Task { await stage() }
    }

    private func layout() {
        message.font = .systemFont(ofSize: 17, weight: .semibold)
        message.textColor = .white
        message.textAlignment = .center
        message.numberOfLines = 0
        message.text = String(localized: "Sending to Peering…")

        var done = UIButton.Configuration.filled()
        done.title = String(localized: "Done")
        done.baseBackgroundColor = UIColor(red: 10 / 255, green: 132 / 255, blue: 1, alpha: 1)
        done.cornerStyle = .capsule
        done.contentInsets = NSDirectionalEdgeInsets(top: 12, leading: 36, bottom: 12, trailing: 36)
        doneButton.configuration = done
        doneButton.addTarget(self, action: #selector(doneTapped), for: .touchUpInside)
        doneButton.isHidden = true

        let stack = UIStackView(arrangedSubviews: [spinner, message, doneButton])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 18
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor, constant: -40),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 32),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -32),
        ])
    }

    private func stage() async {
        let providers = (extensionContext?.inputItems as? [NSExtensionItem] ?? []).flatMap { $0.attachments ?? [] }
        guard let inbox = Self.newBatchFolder() else { return fail(String(localized: "Nothing here could be shared with Peering.")) }

        var staged = 0
        for provider in providers.prefix(Self.itemLimit) where await Self.copy(provider, into: inbox) {
            staged += 1
        }
        guard staged > 0 else {
            try? FileManager.default.removeItem(at: inbox)
            return fail(String(localized: "Nothing here could be shared with Peering."))
        }
        guard staged == providers.count else {
            countAwaitingDone = staged
            return fail(String(localized: "Items left out: \(providers.count - staged). Tap Done to send the rest."))
        }
        await handOver(count: staged)
    }

    private func handOver(count: Int) async {
        let opened = await openPeering()
        if opened {
            finish()
        } else {
            await notifyFilesAreWaiting(count: count)
            fail(String(localized: "Your files are waiting in Peering. Open it to choose where they go."))
        }
    }

    /// When the app cannot be opened from here, a tap on this opens it, and it reads the staged files as it comes forward.
    private func notifyFilesAreWaiting(count: Int) async {
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Send to your Mac")
        content.body = String(localized: "Tap to choose where your files go.")
        content.sound = .default
        let request = UNNotificationRequest(identifier: "share-waiting", content: content, trigger: nil)
        do {
            try await UNUserNotificationCenter.current().add(request)
        } catch {
            return
        }
    }

    private func fail(_ text: String) {
        spinner.stopAnimating()
        message.text = text
        doneButton.isHidden = false
    }

    private static func newBatchFolder() -> URL? {
        guard let group = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID) else { return nil }
        let folder = group.appendingPathComponent(inboxName, isDirectory: true).appendingPathComponent(UUID().uuidString, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            return folder
        } catch {
            return nil
        }
    }

    /// The provider's file is only valid inside the callback, so the copy is made there.
    private static func copy(_ provider: NSItemProvider, into folder: URL) async -> Bool {
        let type = provider.registeredTypeIdentifiers.first { UTType($0)?.conforms(to: .data) == true } ?? UTType.item.identifier
        return await withCheckedContinuation { continuation in
            provider.loadFileRepresentation(forTypeIdentifier: type) { url, _ in
                guard let url else { return continuation.resume(returning: false) }
                let target = freeTarget(for: url.lastPathComponent, in: folder)
                do {
                    try FileManager.default.copyItem(at: url, to: target)
                    continuation.resume(returning: true)
                } catch {
                    continuation.resume(returning: false)
                }
            }
        }
    }

    /// Two shared items can carry one name (two exports both called IMG_0001.jpg), and a copy onto the first failed and dropped the second without a word.
    /// The later one is numbered as Finder would, because the staged name is the name it is sent under and one folder on the Mac holds both.
    private static func freeTarget(for name: String, in folder: URL) -> URL {
        let plain = folder.appendingPathComponent(name)
        guard FileManager.default.fileExists(atPath: plain.path) else { return plain }
        let stem = (name as NSString).deletingPathExtension
        let suffix = (name as NSString).pathExtension
        let numbered = (2...itemLimit).lazy.map { number in
            folder.appendingPathComponent(suffix.isEmpty ? "\(stem) \(number)" : "\(stem) \(number).\(suffix)")
        }
        // One share stages at most `itemLimit` files, so a number in this range is always free; the copy fails as before if none were.
        return numbered.first { !FileManager.default.fileExists(atPath: $0.path) } ?? plain
    }

    /// An extension cannot call `UIApplication.open` directly, so the request goes up the responder chain to the host app's. Only the application object itself is asked: a `UIScene` on the way answers the same selector by raising, which crashed this extension. The extension context is the second try. Reports whether the system took the request.
    private func openPeering() async -> Bool {
        guard let url = URL(string: "peering://send") else { return false }
        if await openThroughApplication(url) { return true }
        return await withCheckedContinuation { continuation in
            extensionContext?.open(url) { continuation.resume(returning: $0) }
        }
    }

    private func openThroughApplication(_ url: URL) async -> Bool {
        guard let applicationClass = NSClassFromString("UIApplication") else { return false }
        let selector = NSSelectorFromString("openURL:options:completionHandler:")
        var responder: UIResponder? = self
        while let current = responder {
            if current.isKind(of: applicationClass), current.responds(to: selector), let implementation = current.method(for: selector) {
                typealias Open = @convention(c) (AnyObject, Selector, URL, [UIApplication.OpenExternalURLOptionsKey: Any], ((Bool) -> Void)?) -> Void
                let open = unsafeBitCast(implementation, to: Open.self)
                return await withCheckedContinuation { continuation in
                    open(current, selector, url, [:]) { continuation.resume(returning: $0) }
                }
            }
            responder = current.next
        }
        return false
    }

    @objc private func doneTapped() {
        guard let count = countAwaitingDone else { return finish() }
        countAwaitingDone = nil
        doneButton.isHidden = true
        spinner.startAnimating()
        message.text = String(localized: "Sending to Peering…")
        Task { await handOver(count: count) }
    }

    private func finish() {
        extensionContext?.completeRequest(returningItems: nil)
    }
}
