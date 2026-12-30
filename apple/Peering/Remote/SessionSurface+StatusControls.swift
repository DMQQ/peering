import PeeringKit
import RemoteCore
import SwiftUI
import UIKit

extension SessionSurface {
    var lockDot: some View { lockButton(framed: true) }

    /// `framed` is false inside the landscape pill, which is the one piece of glass its buttons share.
    /// A tap asks which kind of leaving the Mac alone is meant, rather than locking at once: a lock, a dimmed picture and sleep are three different things to be sure of.
    func lockButton(framed: Bool) -> some View {
        Menu {
            // Tinted per item: SwiftUI offers no modifier on a menu's own content.
            Button { model.lockMac() } label: {
                Label("Lock screen", systemImage: "lock.fill")
            }
            .menuInk()
            Button { model.setPrivacyMode(!model.privacyModeEnabled) } label: {
                Label(
                    model.privacyModeEnabled ? "Restore display brightness" : "Dim displays",
                    systemImage: model.privacyModeEnabled ? "sun.max.fill" : "sun.min.fill"
                )
            }
            .menuInk()
            if model.canChangeMacHost {
                Button(role: .destructive) { confirmsSleepMac = true } label: {
                    Label("Sleep", systemImage: "moon.zzz.fill")
                }
                .menuDanger()
            }
        } label: {
            CapsuleControlLabel(
                symbol: model.privacyModeEnabled ? "lock.shield.fill" : "lock.fill",
                caption: framed ? nil : String(localized: "Lock"),
                tint: model.privacyModeEnabled ? ColorPalette.accent : ColorPalette.ink
            )
            .glassWhen(framed, in: Circle())
            .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(RailButtonStyle(scale: 0.92))
        .confirmationDialog("Put the Mac to sleep?", isPresented: $confirmsSleepMac, titleVisibility: .visible) {
            Button("Sleep", role: .destructive) { model.changeMacHost(HostSettings(sleepNow: true)) }
        } message: {
            Text("This ends the session, and the Mac cannot be reached until something wakes it.")
        }
        .accessibilityLabel("Lock the Mac")
        .accessibilityHint("Choose Lock Screen, Dim Displays or Sleep")
    }

    var mosaicDot: some View { mosaicButton(framed: true) }

    @ViewBuilder
    func mosaicButton(framed: Bool) -> some View {
        if canReturnToMosaic {
            sessionDot(
                symbol: "rectangle.split.2x2",
                label: String(localized: "Back to the mosaic"),
                caption: String(localized: "Mosaic"),
                tint: ColorPalette.accent,
                framed: framed
            ) {
                // The picture is asked for at the end of the movement so the canvas arrives around a window already in place.
                animateBackToMosaic()
            }
            .transition(.scale.combined(with: .opacity))
        }
    }

    /// The way out of an arrangement in one tap: back to the Mac's first display, and the arrangement is forgotten so it does not return.
    var closeMosaicDot: some View { closeMosaicButton(framed: true) }

    @ViewBuilder
    func closeMosaicButton(framed: Bool) -> some View {
        if model.isShowingMosaic {
            sessionDot(
                symbol: "xmark.rectangle",
                label: String(localized: "Close the mosaic", table: "Chrome"),
                caption: String(localized: "Close"),
                framed: framed
            ) {
                withAnimation(Motion.settle) { model.closeMosaic() }
            }
            .transition(.scale.combined(with: .opacity))
        }
    }

    var searchDot: some View {
        sessionDot(symbol: "magnifyingglass", label: String(localized: "Search"), action: openSpotlight)
    }

    var terminalDot: some View { terminalButton(framed: true) }

    func terminalButton(framed: Bool) -> some View {
        sessionDot(
            symbol: terminalRunning > 0 ? "terminal.fill" : "terminal",
            label: terminalRunning > 0
                ? model.hostPlatform.adapt(String(localized: "Mac terminals, \(terminalRunning) running"))
                : model.hostPlatform.adapt(String(localized: "Open Mac terminals")),
            caption: String(localized: "Terminal"),
            tint: terminalWantsAttention ? .orange : nil,
            badge: terminalRunning > 0 ? terminalRunning : nil,
            badgeTint: terminalWantsAttention ? .orange : ColorPalette.accent,
            framed: framed
        ) {
            showsTerminals = true
        }
    }

    func sessionDot(
        symbol: String,
        label: String,
        caption: String? = nil,
        tint: Color? = nil,
        badge: Int? = nil,
        badgeTint: Color = ColorPalette.accent,
        framed: Bool = true,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            CapsuleControlLabel(symbol: symbol, caption: framed ? nil : caption, tint: tint ?? ColorPalette.ink)
                // Plain glass, with the press answered by the button style so one press gets one answer.
                .glassWhen(framed, in: Circle())
                .overlay(alignment: .topTrailing) {
                    if let badge {
                        Text("\(badge)")
                            .font(.system(size: 10, weight: .bold).monospacedDigit())
                            .foregroundStyle(ColorPalette.onInk)
                            .padding(.horizontal, 4)
                            .frame(minWidth: 15, minHeight: 15)
                            .background(badgeTint, in: Capsule())
                            // Tucked inside the circle: outside the bounds it was its own hit region and a tap on the number did nothing.
                            .offset(x: -1, y: 1)
                            .allowsHitTesting(false)
                    }
                }
        }
        // A square hit area: a circle's corners are what a thumb misses.
        .contentShape(Rectangle())
        .buttonStyle(RailButtonStyle(scale: 0.92))
        .accessibilityLabel(label)
    }

    var terminalRunning: Int { model.terminals.filter(\.isRunning).count }

    var terminalWantsAttention: Bool { model.terminals.contains { $0.attention != nil } }

    /// Settings cannot be opened while a session runs, which is the only time anybody wants to silence a Mac, so the switch has to live here.
    var soundButton: some View {
        Button {
            withAnimation(Motion.settle) { model.hostAudioMuted.toggle() }
        } label: {
            PanelTileLabel(
                title: model.hostAudioMuted ? "Unmute" : "Mute",
                systemImage: model.hostAudioMuted ? "speaker.slash" : "speaker.wave.2"
            )
            .foregroundStyle(ColorPalette.ink)
            .panelTile()
        }
        .buttonStyle(RailButtonStyle(scale: 0.9))
        .menuInk()
        .accessibilityLabel(model.hostAudioMuted ? "Unmute the Mac" : "Mute the Mac")
    }

    /// `autoCollapses` is off for the landscape card, which has rows to scroll to and no 2.5 s to read them in.
    func expandStatusBar(autoCollapses: Bool = true) {
        // One thing at a time: with the keyboard up too, there was hardly any picture left between them.
        model.showKeyboard = false
        withAnimation(Motion.morph) {
            statusBarExpanded = true
        }
        model.refreshMacHostSettings()
        // Held so a manual collapse cancels the timer: otherwise the pending collapse fires anyway and springs a hand-closed panel shut again.
        statusBarCollapseTask?.cancel()
        guard autoCollapses else { return }
        statusBarCollapseTask = Task {
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled else { return }
            collapseStatusBar()
        }
    }

    /// The timer waits while the disconnect button is held, and starts over on release. A card opened without one stays without.
    func holdStatusBarOpen(_ isHeld: Bool) {
        guard statusBarCollapseTask != nil else { return }
        if isHeld {
            statusBarCollapseTask?.cancel()
        } else {
            expandStatusBar()
        }
    }

    func collapseStatusBar() {
        statusBarCollapseTask?.cancel()
        statusBarCollapseTask = nil
        withAnimation(Motion.morph) {
            statusBarExpanded = false
        }
    }
}

private extension View {
    @ViewBuilder
    func glassWhen<S: InsettableShape>(_ framed: Bool, in shape: S) -> some View {
        if framed { glassSurface(in: shape) } else { self }
    }
}
