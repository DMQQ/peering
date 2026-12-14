import SwiftUI
import UIKit

/// The Mac's own wallpaper, as it last sent it, with its name over it while the session loads; replaced by the
/// live picture rather than animated into it. A Mac that has never sent one gets the dark stage.
struct ConnectingSequence: View {
    /// 0 reaching the Mac, 1 securing, 2 waiting for the picture, 3 the picture has arrived.
    let reached: Int
    let hostName: String?
    var wallpaper: WallpaperStore.Prepared?
    /// A failure or a slow attempt, told on the same stage rather than on a screen of its own.
    var notice: ConnectingNotice?
    let finished: () -> Void

    @State private var isFinishing = false
    /// A brief light across the Mac's screen the moment the session is up.
    @State private var flash = 0.0

    /// From the moment the session is up until the live picture takes over.
    static let longestFinish: TimeInterval = 0.85

    private static var captions: [String] {
        [String(localized: "Reaching your Mac"), String(localized: "Securing the connection"), String(localized: "Connected")]
    }

    private var caption: String {
        if isFinishing { return String(localized: "Connected") }
        return reached == 0 ? String(localized: "Reaching your Mac") : String(localized: "Securing the connection")
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let wallpaper {
                // Inside a clear overlay so the filled image takes the screen's size instead of setting it.
                Color.clear
                    .overlay {
                        Image(decorative: wallpaper.blurred, scale: 1)
                            .resizable()
                            .scaledToFill()
                    }
                    .overlay(Color.black.opacity(0.45))
                    .clipped()
                    .ignoresSafeArea()
                    .transition(.opacity)
                GeometryReader { proxy in
                    // The display inside the site's MacBook frame, sized to the screen's width with room for the bezel and base.
                    let height = min(proxy.size.width * 0.84 / MacStageMetrics.aspect, proxy.size.height * 0.45)
                    MacDrawing(displayHeight: height) {
                        Image(decorative: wallpaper.sharp, scale: 1)
                            .resizable()
                            .scaledToFill()
                            .overlay(Color.black.opacity(isFinishing ? 0 : 0.25))
                            .overlay(Color.white.opacity(flash))
                            .overlay {
                                screenMark(loaderSize: 44)
                            }
                    }
                    .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
                }
                .transition(.opacity)
            }
            VStack(spacing: 8) {
                Spacer()
                if wallpaper == nil { screenMark(loaderSize: nil).padding(.bottom, 10) }
                Text(hostName ?? String(localized: "Your Mac"))
                    .font(DisplayFont.display(28))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                if let notice {
                    noticeBlock(notice)
                } else {
                    // Every caption laid out hidden, so the row keeps the widest one's size and a new step fades in place.
                    ZStack {
                        ForEach(Self.captions, id: \.self) { Text($0).hidden() }
                        Text(caption)
                            .id(caption)
                            .transition(.opacity)
                    }
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.white.opacity(0.85))
                }
            }
            .padding(.horizontal, 32)
            .shadow(color: .black.opacity(0.45), radius: 10, y: 2)
            .padding(.bottom, 60)
        }
        .animation(.easeInOut(duration: 0.3), value: reached)
        .animation(.easeOut(duration: 0.3), value: isFinishing)
        .animation(Motion.settle, value: notice)
        .accessibilityElement(children: .combine)
        .task(id: reached) { await finishIfArrived() }
    }

    @ViewBuilder
    private func screenMark(loaderSize: CGFloat?) -> some View {
        if isFinishing {
            ConnectedMark()
        } else if notice?.isFailure == true {
            ConnectingFailureMark()
        } else if let loaderSize {
            MacLoader(size: loaderSize)
        } else {
            MacLoader()
        }
    }

    private func noticeBlock(_ notice: ConnectingNotice) -> some View {
        VStack(spacing: 18) {
            Text(notice.text)
                .font(notice.isFailure ? .subheadline.weight(.semibold) : .subheadline)
                .foregroundStyle(.white.opacity(notice.isFailure ? 1 : 0.9))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(notice.isFailure ? 16 : 0)
                .background {
                    if notice.isFailure {
                        // Outlined, with a dark backing only so the message stays legible over any wallpaper.
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(.black.opacity(0.4))
                            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.7), lineWidth: 1.5))
                    }
                }
            if notice.isFailure {
                Button(notice.actionTitle, action: notice.action)
                    .font(.subheadline.weight(.semibold))
                    .modifier(ProminentCapsule())
                    .accessibilityHint(notice.text)
            } else {
                Button(notice.actionTitle, action: notice.action)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white.opacity(0.85))
                    .buttonStyle(RailButtonStyle(scale: 0.98))
            }
        }
        .padding(.top, 6)
        .transition(.opacity)
    }

    private func finishIfArrived() async {
        guard reached >= 3, !isFinishing else { return }
        isFinishing = true
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        withAnimation(.easeOut(duration: 0.12)) { flash = 0.35 }
        withAnimation(.easeOut(duration: 0.5).delay(0.12)) { flash = 0 }
        try? await Task.sleep(for: .seconds(Self.longestFinish))
        guard !Task.isCancelled else { return }
        finished()
    }
}

/// What the connecting stage says when the attempt is slow or has failed, and the one way out it offers.
struct ConnectingNotice: Equatable {
    let text: String
    let isFailure: Bool
    let actionTitle: String
    let action: () -> Void

    static func == (lhs: ConnectingNotice, rhs: ConnectingNotice) -> Bool {
        lhs.text == rhs.text && lhs.isFailure == rhs.isFailure
    }
}

/// A check drawn in one stroke inside a ring that pops in, for the moment the session is up.
private struct ConnectedMark: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawn: CGFloat = 0
    @State private var popped = false

    var body: some View {
        ZStack {
            Circle()
                .fill(ColorPalette.accent)
            CheckShape()
                .trim(from: 0, to: drawn)
                .stroke(.white, style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
                .padding(15)
        }
        .frame(width: 52, height: 52)
        .scaleEffect(popped ? 1 : 0.4)
        .opacity(popped ? 1 : 0)
        .onAppear {
            if reduceMotion { popped = true; drawn = 1; return }
            withAnimation(.spring(response: 0.32, dampingFraction: 0.6)) { popped = true }
            withAnimation(.easeOut(duration: 0.3).delay(0.12)) { drawn = 1 }
        }
    }
}

private nonisolated struct CheckShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY + rect.height * 0.05))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.36, y: rect.maxY - rect.height * 0.12))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.12))
        return path
    }
}
