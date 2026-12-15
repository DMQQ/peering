import UIKit
import UniformTypeIdentifiers

/// The share sheet's "Peering": copies what was shared into the App Group and hands over to the app, which holds the connection to the Mac. An extension has too little memory and time to dial and stream a file itself.
final class ShareViewController: UIViewController {
    /// The folder the app reads, ``ShareInbox`` in the app target. Keep the two names the same.
    private static let groupID = "group.pl.dmq.peering"
    private static let inboxName = "ShareInbox"

    private let spinner = UIActivityIndicatorView(style: .large)
    private let message = UILabel()
    private let openButton = UIButton(type: .system)
    private let doneButton = UIButton(type: .system)

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(white: 0.08, alpha: 1)
        overrideUserInterfaceStyle = .dark
        layout()
        spinner.startAnimating()
        Task { await stage() }
    }

    private func layout() {
        message.font = .preferredFont(forTextStyle: .headline)
        message.textColor = .white
        message.textAlignment = .center
        message.numberOfLines = 0
        message.text = String(localized: "Preparing…")

        var open = UIButton.Configuration.filled()
        open.title = String(localized: "Open Peering")
        open.baseBackgroundColor = UIColor(red: 10 / 255, green: 132 / 255, blue: 1, alpha: 1)
        open.cornerStyle = .capsule
        openButton.configuration = open
        openButton.addTarget(self, action: #selector(openPeering), for: .touchUpInside)
        openButton.isHidden = true

        var done = UIButton.Configuration.plain()
        done.title = String(localized: "Done")
        doneButton.configuration = done
        doneButton.addTarget(self, action: #selector(finish), for: .touchUpInside)
        doneButton.isHidden = true

        let stack = UIStackView(arrangedSubviews: [spinner, message, openButton, doneButton])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -24),
        ])
    }

    private func stage() async {
        let providers = (extensionContext?.inputItems as? [NSExtensionItem] ?? []).flatMap { $0.attachments ?? [] }
        guard let inbox = Self.newBatchFolder() else { return show(String(localized: "Nothing here could be shared with Peering."), canOpen: false) }

        var staged = 0
        for provider in providers.prefix(50) {
            if await Self.copy(provider, into: inbox) { staged += 1 }
        }
        if staged == 0 {
            try? FileManager.default.removeItem(at: inbox)
            show(String(localized: "Nothing here could be shared with Peering."), canOpen: false)
        } else {
            show(String(localized: "Ready. Open Peering to send it to your Mac."), canOpen: true)
        }
    }

    private func show(_ text: String, canOpen: Bool) {
        spinner.stopAnimating()
        message.text = text
        openButton.isHidden = !canOpen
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
                let target = folder.appendingPathComponent(url.lastPathComponent)
                do {
                    try FileManager.default.copyItem(at: url, to: target)
                    continuation.resume(returning: true)
                } catch {
                    continuation.resume(returning: false)
                }
            }
        }
    }

    /// An extension may not call `UIApplication.open`, so the request goes up the responder chain to the host app's, which is what the system's own share targets do.
    @objc private func openPeering() {
        guard let url = URL(string: "peering://send") else { return }
        var responder: UIResponder? = self
        while let current = responder {
            if current.responds(to: NSSelectorFromString("openURL:")) && !(current is UIViewController) {
                current.perform(NSSelectorFromString("openURL:"), with: url)
                break
            }
            responder = current.next
        }
        finish()
    }

    @objc private func finish() {
        extensionContext?.completeRequest(returningItems: nil)
    }
}
