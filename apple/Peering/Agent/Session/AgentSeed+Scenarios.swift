#if DEBUG
import Foundation
import PeeringKit
import RemoteCore

/// Which chat the UI tests find on launch, chosen by `-Peering.seedAgentScenario <name>`; with none, ``AgentSeed`` draws the App Store capture.
enum AgentSeedScenario: String {
    case bashAsk
    case questionAsk
    case working
    case empty
    case threeLive
    case tripPhotos

    static var requested: AgentSeedScenario? {
        UserDefaults.standard.string(forKey: "Peering.seedAgentScenario").flatMap(Self.init(rawValue:))
    }
}

extension AgentSeed {
    /// With `-Peering.seedFakeMac 1` the phone behaves as if a Mac were connected, so chats can be driven with no host. Nothing goes on a wire; ``MacSession/answerSeededApproval(_:decision:in:)`` and ``MacSession/startSeededChat(directory:)`` stand in for the Mac's replies.
    static var wantsFakeMac: Bool {
        isRequested && UserDefaults.standard.bool(forKey: "Peering.seedFakeMac")
    }

    static func seedID(_ number: Int) -> UUID {
        UUID(uuidString: String(format: "5EED0000-0000-4000-8000-%012d", number))!
    }

    static func scenarioSessions(_ scenario: AgentSeedScenario) -> [RemoteAgentSession] {
        switch scenario {
        case .bashAsk:
            return [chat(1, "orders-service", state: .awaitingApproval, payloads: asked(bashCall, reason: "Runs the project's test suite, which writes to the build folder."))]
        case .questionAsk:
            return [chat(1, "orders-service", state: .awaitingApproval, payloads: asked(questionCall, reason: nil))]
        case .working:
            return [chat(1, "orders-service", state: .working, payloads: [
                .userPrompt(text: "Add a discount to orders over $100."),
                .turnStarted,
            ])]
        case .empty:
            return [chat(1, "orders-service", state: .idle, payloads: [])]
        case .tripPhotos:
            return [chat(1, told("Trip photos"), state: .awaitingApproval, payloads: tripPhotos)]
        case .threeLive:
            return ["api", "web", "docs"].enumerated().map { chat($0.offset + 1, $0.element, state: .idle, payloads: []) }
        }
    }

    static func newChat(number: Int, directory: String) -> RemoteAgentSession {
        chat(number, "new chat", state: .idle, payloads: [], directory: directory)
    }

    private static func chat(
        _ number: Int,
        _ folder: String,
        state: AgentSessionState,
        payloads: [AgentStreamEvent.Payload],
        directory: String? = nil
    ) -> RemoteAgentSession {
        let info = AgentSessionInfo(
            id: seedID(number),
            agentID: "claude",
            title: "Claude Code · \(folder)",
            directory: directory ?? "/Users/demo/\(folder)",
            state: state,
            lastIndex: 0,
            model: "claude-opus-5-5",
            permissionMode: .manual,
            permissionModes: [.manual, .acceptEdits, .auto],
            createdAt: .now - 600
        )
        var session = RemoteAgentSession(info)
        for payload in payloads { session.transcript.apply(payload) }
        session.isLoaded = true
        return session
    }

    private static func asked(_ call: AgentToolCall, reason: String?) -> [AgentStreamEvent.Payload] {
        [
            .userPrompt(text: "Get the orders service ready to ship."),
            .turnStarted,
            .approvalRequested(approvalID: "a1", call: call, reason: reason),
        ]
    }

    private static let bashCall = AgentToolCall(id: "t1", name: "Bash", title: "Run npm test", detail: "npm test --workspace orders")

    private static let questionCall = AgentToolCall(
        id: "q1", name: "AskUserQuestion", title: "Asks a question",
        questions: [
            AgentQuestion(header: "Database", question: "Which database should orders use?", options: [
                AgentToolOption(label: "Postgres"), AgentToolOption(label: "SQLite"),
            ]),
            AgentQuestion(header: "Auth", question: "How should callers authenticate?", options: [
                AgentToolOption(label: "API key"), AgentToolOption(label: "OAuth"),
            ]),
            AgentQuestion(header: "Deploy", question: "Where should it deploy?", options: [
                AgentToolOption(label: "Fly.io"), AgentToolOption(label: "Render"),
            ]),
        ]
    )
}

extension MacSession {
    /// The Mac's reply to an answer: the ask is resolved and a notice names what was sent, so a test can read what reached the wire.
    func answerSeededApproval(_ approvalID: String, decision: AgentApprovalDecision, in id: UUID) {
        guard let index = agentSessions.firstIndex(where: { $0.id == id }) else { return }
        let sent: String
        switch decision {
        case .allow: sent = "You allowed this"
        case .deny: sent = "You denied this"
        case .choose(let answers): sent = "Answered: \(answers.joined(separator: ", "))"
        }
        agentSessions[index].transcript.apply(.approvalResolved(approvalID: approvalID, decision: decision))
        agentSessions[index].transcript.apply(.notice(text: sent))
        refreshAgentCards()
    }

    func startSeededChat(directory: String?) {
        let session = AgentSeed.newChat(number: 100 + agentSessions.count, directory: directory ?? "/Users/demo/new")
        agentSessions.append(session)
        refreshAgentCards()
    }

    /// Answers a listing the way the Mac would: a request naming no path is the home folder.
    func answerSeededListing(_ path: String?, sessionID id: UUID) {
        let resolved = path ?? "/Users/demo"
        let folder = { (name: String) in
            RemoteDirectoryEntry(name: name, isDirectory: true, isSymlink: false, size: 0, permissions: "drwxr-xr-x", modified: nil)
        }
        let file = { (name: String) in
            RemoteDirectoryEntry(name: name, isDirectory: false, isSymlink: false, size: 2048, permissions: "-rw-r--r--", modified: nil)
        }
        let entries = resolved == "/Users/demo"
            ? AgentSeed.storeFiles ?? [folder("Documents"), folder("Downloads"), folder("Projects"), file("notes.txt")]
            : [folder("orders-service"), file("README.md")]
        let listing = RemoteDirectory(entries: entries, isTruncated: false)
        directories[RemoteDirectoryKey(terminalID: id, path: path)] = listing
        directories[RemoteDirectoryKey(terminalID: id, path: resolved)] = listing
        if browsingPaths[id] == nil { browsingPaths[id] = resolved }
    }

    /// The Mac's answer to the chat folder picker, one runloop turn after the request like a fast local network: three levels of folders under the demo home.
    func answerSeededBrowse(_ path: String?) {
        let resolved = path ?? "/Users/demo"
        let folder = { (name: String) in
            RemoteDirectoryEntry(name: name, isDirectory: true, isSymlink: false, size: 0, permissions: "drwxr-xr-x", modified: nil)
        }
        let names = resolved == "/Users/demo" ? ["Documents", "Downloads", "Projects"] : ["alpha", "beta", "gamma"]
        let start = agentPicker.startPath ?? "/Users/demo"
        Task { @MainActor in
            self.agentPicker = AgentPickerState(path: resolved, startPath: start, entries: names.map(folder), isLoading: false, failure: nil)
        }
    }

    /// A file whose first line is far wider than the screen, so wrapping can be told from scrolling.
    func answerSeededPreview(_ path: String, sessionID id: UUID) {
        let wide = "const readings = [" + (1...40).map { "\($0 * 137)" }.joined(separator: ", ") + "];"
        let text = (["// notes", wide] + (1...60).map { "line \($0): some ordinary text" }).joined(separator: "\n")
        let data = Data(text.utf8)
        filePreview = RemoteFilePreview(terminalID: id, path: path, totalBytes: data.count, data: data, isComplete: true)
    }

    /// A Mac that is only a name.
    func becomeSeededMac() {
        showWithoutWire(.ready)
        hostName = UserDefaults.standard.string(forKey: "Peering.seedMacName") ?? "Demo Mac"
        // A real Mac's picture has a size, and touches are mapped onto it; 16:10 letterboxes a portrait phone as a real display does.
        picture = PictureIdentity(sourceID: nil, pixelSize: CGSize(width: 2880, height: 1800), contentMovesOnItsOwn: false)
        // A store still is drawn over the picture, so the chrome must read as a live stream beside it.
        if UserDefaults.standard.string(forKey: "Peering.seedPicture") != nil {
            connectionPath = .lan
            isVideoStreaming = true
            // Only agent events publish, and a seeded chat has none: without this no Live Activity starts.
            Task { @MainActor [weak self] in self?.publishAgentWidget() }
        }
        refreshAgentCards()
        // `-Peering.seedRailApps <count>`: that many running apps, enough to overflow the landscape rail and the portrait dock.
        let appCount = UserDefaults.standard.integer(forKey: "Peering.seedRailApps")
        if appCount > 0 { catalog = AgentSeed.runningApps(appCount) }
        seedStoreMac()
    }
}

extension AgentSeed {
    /// One display and `count` running apps, "App 1" on, each with one window and the second with two.
    static func runningApps(_ count: Int) -> CaptureCatalog {
        let size = CGSize(width: 1440, height: 900)
        let apps = (1...count).map { index in
            CaptureSourceDescriptor(kind: .application, title: "App \(index)", bundleIdentifier: "seed.app\(index)", source: .application(Int32(1000 + index)), pixelSize: size)
        }
        let windows = (1...count).flatMap { index in
            (1...(index == 2 ? 2 : 1)).map { number in
                CaptureSourceDescriptor(kind: .window, title: "App \(index) window \(number)", subtitle: "App \(index)", bundleIdentifier: "seed.app\(index)", source: .window(UInt32(index * 10 + number)), pixelSize: size)
            }
        }
        let display = CaptureSourceDescriptor(kind: .display, title: "Display", source: .display(1), pixelSize: CGSize(width: 2880, height: 1800))
        return CaptureCatalog(displays: [display], applications: apps, windows: windows)
    }
}

extension SessionModel {
    func installSeededMac() {
        guard AgentSeed.wantsFakeMac else { return }
        let session = MacSession(model: self, renderer: renderer)
        place(session, replacing: nil)
        session.becomeSeededMac()
        if UserDefaults.standard.bool(forKey: "Peering.seedFileOffers") {
            receiveFile(FileOffer(name: "report.pdf", path: "/Users/demo/Desktop/report.pdf", byteCount: 2_100_000, isFolder: false))
            receiveFile(FileOffer(name: "Photos", path: "/Users/demo/Pictures/Photos", byteCount: nil, isFolder: true))
        }
        // As a real Mac's first frame would: the connecting screen stays up until a picture arrives, and notes the count only once it is shown.
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            self?.frameArrived += 1
        }
    }
}
#endif
