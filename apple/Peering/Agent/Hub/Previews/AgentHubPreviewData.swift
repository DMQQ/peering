#if DEBUG
import PeeringKit
import RemoteCore
import SwiftUI

/// Made-up agent chats, routines and chat-board rows for canvases. Every name is invented.
enum AgentHubPreviewData {
    static let macID = UUID()

    static let nightlyRoutine = AgentRoutine(
        name: "Nightly test run", agentID: "claude", directory: "/Users/demo/orders-service",
        prompt: "Run the test suite and report anything that fails.",
        schedule: .daily(hour: 2, minute: 30, weekdays: [2, 3, 4, 5, 6]),
        permissionMode: .auto,
        lastRun: AgentRoutineRun(startedAt: .now.addingTimeInterval(-8 * 3_600), outcome: .succeeded),
        nextRunAt: .now.addingTimeInterval(17 * 3_600)
    )

    static let dependencyRoutine = AgentRoutine(
        name: "Dependency check", agentID: "codex", directory: "/Users/demo/web-app",
        prompt: "List outdated packages and open no pull requests.",
        schedule: .every(minutes: 360),
        permissionMode: .manual,
        isEnabled: false,
        lastRun: AgentRoutineRun(
            startedAt: .now.addingTimeInterval(-86_400), outcome: .failed, detail: "Codex was not signed in."
        )
    )

    static let routines = [nightlyRoutine, dependencyRoutine]

    static let chatBoard: [ChatBoardEntry] = [
        ChatBoardEntry(
            id: UUID(), macSessionID: macID, macName: "Studio", agentID: "claude",
            title: "Claude Code · orders-service", snippet: "Allow running npm test?",
            state: .awaitingApproval, isPaused: false, changedAt: .now.addingTimeInterval(-120), isUnread: true
        ),
        ChatBoardEntry(
            id: UUID(), macSessionID: macID, macName: "Studio", agentID: "codex",
            title: "Codex · web-app", snippet: "Refactored the cart totals.",
            state: .idle, isPaused: false, changedAt: .now.addingTimeInterval(-3_600), isUnread: false
        ),
        ChatBoardEntry(
            id: UUID(), macSessionID: macID, macName: "Office iMac", agentID: "opencode",
            title: "A very long chat title that keeps going past the end of the row to test truncation",
            snippet: nil, state: .working, isPaused: true, changedAt: .now.addingTimeInterval(-86_400), isUnread: false
        ),
    ]

    /// A model on a connected Mac whose active session carries the given routines and chats.
    static func model(
        _ state: PreviewState = .connected(.lan),
        routines: [AgentRoutine]? = nil,
        chats: [RemoteAgentSession]? = nil
    ) -> SessionModel {
        let model = SessionModel.preview(state)
        if let routines { model.activeSession?.agentRoutines = routines }
        if let chats {
            model.activeSession?.agentSessions = chats
            model.activeSession?.agentCards = chats.map { AgentCardDigest($0) }
        }
        return model
    }

    static let seededChats = AgentSeed.sessions()

    static var seededSessionID: UUID { seededChats.first?.id ?? UUID() }

    static let changedFiles: [AgentChangedFile] = [
        AgentChangedFile(path: "Sources/Orders/Cart.swift", kind: .modified, added: 14, removed: 3, diff: nil),
        AgentChangedFile(path: "Sources/Orders/Totals.swift", kind: .added, added: 58, removed: 0, diff: nil),
        AgentChangedFile(path: "Tests/OrdersTests/TotalsTests.swift", kind: .added, added: 31, removed: 0, diff: nil),
        AgentChangedFile(path: "Notes/old-plan.md", kind: .deleted, added: 0, removed: 22, diff: nil),
    ]
}

extension View {
    /// The environment of ``View/previewEnvironment(_:)`` around a model the caller has already filled in.
    func agentPreview(_ model: SessionModel) -> some View {
        environment(model)
            .environment(model.storeManager)
            .preferredColorScheme(.dark)
    }

    /// The backdrop and colour scheme every screen is drawn on, for a view that needs no model.
    func darkPreviewCanvas() -> some View {
        padding()
            .background(ColorPalette.backdrop)
            .preferredColorScheme(.dark)
    }
}
#endif
