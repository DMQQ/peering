import Darwin
import Foundation
import PeeringKit
import RemoteCore
import os

extension TerminalSessionManager {
    func create(ownerClientID: String, sink: @escaping Sink) {
        let id = UUID()
        let name = lock.withLock { unusedTerminalName() }
        var masterFD: Int32 = -1
        var slaveFD: Int32 = -1
        var size = winsize(ws_row: 30, ws_col: 100, ws_xpixel: 0, ws_ypixel: 0)
        guard openpty(&masterFD, &slaveFD, nil, nil, &size) == 0 else {
            sink(.failed(sessionID: nil, message: "Could not create a terminal."))
            return
        }

        let master = FileHandle(fileDescriptor: masterFD, closeOnDealloc: true)
        let slave = FileHandle(fileDescriptor: slaveFD, closeOnDealloc: true)
        let shell = LoginShell.path
        let process = Self.shellProcess(running: shell, on: slave)

        let session = Session(id: id, ownerClientID: ownerClientID, name: name, process: process, master: master)
        process.terminationHandler = { [weak self, weak session] process in
            guard let self, let session else { return }
            self.didExit(session, status: process.terminationStatus)
        }
        installReader(for: session)

        do {
            lock.withLock { sessions[id] = session }
            try process.run()
            try? slave.close()
            // Closed, or the host began to quit, while it was being launched: neither found anything running to end, so it is ended here and never announced.
            guard lock.withLock({ sessions[id] === session && !quitBegun }) else { return process.terminate() }
            if shell.hasSuffix("bash") { Self.installFinishHook(shell: shell, into: master) }
            sink(.created(lock.withLock { session.info }))
            terminalLog.notice("started terminal \(name, privacy: .public) \(id.uuidString, privacy: .public)")
        } catch {
            Analytics.failed(error, in: .terminal)
            _ = lock.withLock { sessions.removeValue(forKey: id) }
            master.readabilityHandler = nil
            try? master.close()
            try? slave.close()
            sink(.failed(sessionID: id, message: "Could not start the login shell: \(error.localizedDescription)"))
        }
    }

    /// The login shell, not yet started, with the pty's other end as its terminal.
    private static func shellProcess(running shell: String, on slave: FileHandle) -> Process {
        let process = Process()
        // Process does not make the pty the child's controlling terminal; `script` does the setsid/TIOCSCTTY
        // setup, so job control and password prompts work.
        process.executableURL = URL(fileURLWithPath: "/usr/bin/script")
        process.arguments = ["-q", "/dev/null", shell, "-l"]
        process.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
        var environment = ProcessInfo.processInfo.environment
        environment["TERM"] = "xterm-256color"
        environment["COLORTERM"] = "truecolor"
        // The phone replays bytes onto a grid, which full-screen alternate-screen repaints defeat.
        environment["CLAUDE_CODE_DISABLE_ALTERNATE_SCREEN"] = "1"
        if shell.hasSuffix("zsh") { installZshFinishHook(into: &environment) }
        process.environment = environment
        process.standardInput = slave
        process.standardOutput = slave
        process.standardError = slave
        return process
    }

    private func installReader(for session: Session) {
        session.master.readabilityHandler = { [weak self, weak session] handle in
            guard let self, let session else { return }
            let data = handle.availableData
            if data.isEmpty { handle.readabilityHandler = nil; return }
            self.received(data, from: session)
        }
    }

    /// Stops reading a client's shells while its connection is backed up. The kernel's pty buffer then fills and the program blocks on its own write, so nothing is lost and nothing piles up here.
    func setOutputPaused(_ paused: Bool, clientID: String) {
        // The reader is swapped under the lock: done after it, a pause and a resume from two threads could land in the other order and leave a shell unread with no pause left to lift.
        lock.withLock {
            // Without a sink nothing is sent, so there is nothing to hold back, and a pause reported late by a connection already gone would never be lifted.
            guard !paused || sinks.sink(for: clientID) != nil else { return }
            for session in sessions.values where session.ownerClientID == clientID && session.isRunning && session.isOutputPaused != paused {
                session.isOutputPaused = paused
                if paused {
                    session.master.readabilityHandler = nil
                } else {
                    installReader(for: session)
                }
            }
        }
    }

    /// One statement each, so it survives being typed onto one line. Both write the OSC marker
    /// ``TerminalCommandFinishDetector`` looks for, only after the five-second threshold.
    static let zshFinishHookLine =
        #"zmodload zsh/datetime 2>/dev/null; __mc_preexec(){ __mc_t0=$EPOCHREALTIME; __mc_cmd=$1; }; __mc_precmd(){ local __mc_s=$?; if [[ -n $__mc_t0 ]]; then local __mc_d=$(( (EPOCHREALTIME - __mc_t0) * 1000 )); __mc_d=${__mc_d%.*}; if (( __mc_d >= 5000 )); then printf '\033]9999;%s;%s;%s\007' "$__mc_d" "$__mc_s" "$(printf %s "$__mc_cmd" | base64 | tr -d '\n')"; fi; unset __mc_t0; fi }; precmd_functions+=(__mc_precmd); preexec_functions+=(__mc_preexec)"#

    static let bashFinishHookLine =
        #"export HISTTIMEFORMAT="%s "; set -o history; __mc_last=""; __mc_precmd(){ local __mc_s=$?; local __mc_line; __mc_line=$(history 1); local __mc_ts=$(printf '%s\n' "$__mc_line" | awk '{print $2}'); local __mc_cmd=$(printf '%s\n' "$__mc_line" | awk '{$1="";$2="";print}' | sed 's/^  *//'); local __mc_now=$(date +%s); local __mc_d=$(( (__mc_now - __mc_ts) * 1000 )); if [ "$__mc_line" != "$__mc_last" ] && [ "$__mc_d" -ge 5000 ]; then printf '\033]9999;%s;%s;%s\007' "$__mc_d" "$__mc_s" "$(printf %s "$__mc_cmd" | base64 | tr -d '\n')"; fi; __mc_last="$__mc_line"; }; PROMPT_COMMAND="__mc_precmd${PROMPT_COMMAND:+;$PROMPT_COMMAND}""#

    /// Points zsh at wrapper dotfiles that source the real ones and add the finish hook, so it is not typed input.
    static func installZshFinishHook(into environment: inout [String: String]) {
        let wrapper = FileManager.default.temporaryDirectory.appendingPathComponent("peering-zdotdir", isDirectory: true)
        let home = environment["ZDOTDIR"] ?? NSHomeDirectory()
        func forward(_ name: String, extra: String = "") -> String {
            """
            ZDOTDIR=$PEERING_USER_ZDOTDIR
            [[ -f $ZDOTDIR/\(name) ]] && source $ZDOTDIR/\(name)
            \(extra)ZDOTDIR=$PEERING_WRAPPER_ZDOTDIR

            """
        }
        let zshrc = forward(".zshrc", extra: zshFinishHookLine + "\n")
        let zlogin = forward(".zlogin", extra: "")
            + "if [[ -n $PEERING_HAD_ZDOTDIR ]]; then ZDOTDIR=$PEERING_USER_ZDOTDIR; else unset ZDOTDIR; fi\n"
        let files = [
            ".zshenv": forward(".zshenv"),
            ".zprofile": forward(".zprofile"),
            ".zshrc": "[[ $HISTFILE == $PEERING_WRAPPER_ZDOTDIR/* ]] && HISTFILE=$PEERING_USER_ZDOTDIR/${HISTFILE:t}\n" + zshrc,
            ".zlogin": zlogin,
        ]
        do {
            try FileManager.default.createDirectory(at: wrapper, withIntermediateDirectories: true)
            for (name, text) in files {
                try text.write(to: wrapper.appendingPathComponent(name), atomically: true, encoding: .utf8)
            }
        } catch {
            terminalLog.error("could not write the zsh wrapper: \(error.localizedDescription, privacy: .public)")
            return
        }
        environment["PEERING_USER_ZDOTDIR"] = home
        environment["PEERING_WRAPPER_ZDOTDIR"] = wrapper.path
        if environment["ZDOTDIR"] != nil { environment["PEERING_HAD_ZDOTDIR"] = "1" }
        environment["ZDOTDIR"] = wrapper.path
    }

    /// Typed like keystrokes, so it echoes once. Only bash, which has no `ZDOTDIR` equivalent for a login shell.
    static func installFinishHook(shell: String, into master: FileHandle) {
        let line = bashFinishHookLine
        guard let data = (line + "\n").data(using: .utf8) else { return }
        try? master.write(contentsOf: data)
    }

    func received(_ data: Data, from session: Session) {
        let (attention, finishes, question, name, identityQueries): (
            TerminalAttentionKind?, [TerminalCommandFinishDetector.Finish], String?, String, Int
        ) = lock.withLock {
            guard sessions[session.id] === session else { return (nil, [], nil, "", 0) }
            session.history.append(data)
            let kind = session.attentionDetector.receive(data)
            return (kind, session.finishDetector.receive(data), session.attentionDetector.question, session.name, session.identityQuery.receive(data))
        }
        for _ in 0..<identityQueries { answerIdentityQuery(in: session) }

        send(.output(sessionID: session.id, data: data), to: session.ownerClientID)
        if let attention { announce(attention, question: question, in: session, named: name) }
        for finish in finishes { announce(finish, in: session, named: name) }
    }

    /// Here and not on the phone: a phone may be away, and a history replayed to one must not be answered twice.
    private func answerIdentityQuery(in session: Session) {
        do { try session.master.write(contentsOf: TerminalIdentityQuery.answer) } catch {
            terminalLog.error("could not tell a shell what its terminal is: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// `name` is the shell's name as read under the lock: a rename can land while this runs on the pty's reader thread.
    private func announce(_ attention: TerminalAttentionKind, question: String?, in session: Session, named name: String) {
        // The prompt itself says which password; the sentence is the fallback.
        let waiting = attention == .password
            ? "Terminal \u{201C}\(name)\u{201D} is waiting for a password."
            : "Terminal \u{201C}\(name)\u{201D} is waiting for confirmation."
        let message = question ?? waiting
        send(.attention(sessionID: session.id, kind: attention, message: message), to: session.ownerClientID)
        push(session: session, title: "Terminal needs you", message: message)
    }

    private func announce(_ finish: TerminalCommandFinishDetector.Finish, in session: Session, named name: String) {
        send(
            .commandFinished(
                sessionID: session.id,
                command: finish.command,
                duration: finish.duration,
                exitStatus: finish.exitStatus
            ),
            to: session.ownerClientID
        )
        let named = finish.command.map { "\u{201C}\($0)\u{201D}" } ?? "Terminal \u{201C}\(name)\u{201D}"
        let message = "\(named) finished after \(TerminalCommandFinishDetector.spokenDuration(finish.duration, locale: Locale(identifier: "en")))."
        push(session: session, title: "Terminal finished", message: message)
    }

    func push(session: Session, title: String, message: String) {
        guard let token = pushableToken(for: session.ownerClientID) else { return }
        onPushNeeded(token, title, message)
    }

    func didExit(_ session: Session, status: Int32) {
        session.master.readabilityHandler = nil
        lock.withLock {
            guard sessions[session.id] === session else { return }
            session.isRunning = false
            session.history.exited()
        }
        send(.exited(sessionID: session.id, status: status), to: session.ownerClientID)
        terminalLog.notice("terminal \(session.id.uuidString, privacy: .public) exited with \(status)")
    }

    func close(id: UUID, ownerClientID: String) {
        guard let (session, wasRunning, abandoned) = lock.withLock({ () -> (Session, Bool, [PendingWrite])? in
            guard sessions[id]?.ownerClientID == ownerClientID, let session = sessions.removeValue(forKey: id) else { return nil }
            // A write through this shell cannot finish, so it is dropped here rather than refused chunk by chunk.
            return (session, session.isRunning, uploads.abandonAll { key, _ in key.sessionID == id })
        }) else { return }
        session.master.readabilityHandler = nil
        // Asked of the process too: `terminate()` raises on one not yet launched, and the shell is in the table before it is run.
        if wasRunning, session.process.isRunning { session.process.terminate() }
        try? session.master.close()
        Self.discard(abandoned)
        send(.closed(sessionID: id), to: ownerClientID)
        terminalLog.notice("closed terminal \(id.uuidString, privacy: .public)")
    }

    /// - Parameter clientID: whose, or nil for every phone's.
    func closeShells(ownedBy clientID: String?) {
        let owned = lock.withLock { sessions.values.filter { clientID == nil || $0.ownerClientID == clientID }.map { ($0.id, $0.ownerClientID) } }
        for (id, owner) in owned { close(id: id, ownerClientID: owner) }
    }

    func send(_ event: TerminalEvent, to clientID: String) {
        lock.withLock { sinks.sink(for: clientID) }?(event)
    }
}
