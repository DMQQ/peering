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
    static let longestFinish: TimeInterval = 1.05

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
            ConnectingStage(wallpaper: wallpaper, screenDim: isFinishing ? 0 : 0.3, flash: flash, zoomsIn: isFinishing,
                            bottomReserve: wallpaper == nil ? 0 : ConnectingStage<EmptyView>.textBottom,
                            topReserve: wallpaper == nil ? 0 : ConnectingStage<EmptyView>.textTop) {
                screenMark(loaderSize: 44)
            }
            // The name and the one line under it ride above the Mac, where they are read first; a failure or a slow attempt keeps the bottom, next to its button.
            if wallpaper != nil {
                VStack(spacing: 8) {
                    heading
                    if notice == nil { captionRow }
                    Spacer()
                    if let notice { noticeBlock(notice) }
                }
                .padding(.horizontal, 32)
                .padding(.top, 64)
                .padding(.bottom, ConnectingStage<EmptyView>.bottomInset)
                .shadow(color: .black.opacity(0.45), radius: 10, y: 2)
                .opacity(isFinishing ? 0 : 1)
                .animation(.easeIn(duration: 0.3).delay(0.25), value: isFinishing)
            } else {
                VStack(spacing: 8) {
                    Spacer()
                    screenMark(loaderSize: nil).padding(.bottom, 10)
                    heading
                    if let notice { noticeBlock(notice) } else { captionRow }
                }
                .padding(.horizontal, 32)
                .padding(.bottom, ConnectingStage<EmptyView>.bottomInset)
                .shadow(color: .black.opacity(0.45), radius: 10, y: 2)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: reached)
        .animation(.easeOut(duration: 0.3), value: isFinishing)
        .animation(Motion.settle, value: notice)
        .accessibilityElement(children: .combine)
        .task(id: reached) { await finishIfArrived() }
    }

    private var heading: some View {
        Text(hostName ?? String(localized: "Your Mac"))
            .font(DisplayFont.display(28))
            .foregroundStyle(.white)
            .lineLimit(1)
    }

    private var captionRow: some View {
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
        VStack(spacing: 16) {
            if notice.isFailure {
                failureCard(notice)
            } else {
                Text(notice.text)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.9))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if !notice.actionTitle.isEmpty {
                    Button(notice.actionTitle, action: notice.action)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white.opacity(0.85))
                        .buttonStyle(RailButtonStyle(scale: 0.98))
                }
            }
        }
        .padding(.top, 6)
        .transition(.opacity)
    }

    /// Glass over any wallpaper, the reason in plain type beside a small mark, and a quiet way out: the message is the content, so the button is not the loudest thing on the screen.
    private func failureCard(_ notice: ConnectingNotice) -> some View {
        VStack(spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(ColorPalette.caution)
                    .padding(.top, 1)
                Text(notice.text)
                    .font(.subheadline)
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(16)
            .glassSurface(in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            Button(notice.actionTitle, action: notice.action)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 28)
                .frame(height: 44)
                .glassSurface(in: Capsule(), interactive: true)
                .contentShape(Capsule())
                .buttonStyle(RailButtonStyle(scale: 0.96))
                .accessibilityHint(notice.text)
        }
    }

    private func finishIfArrived() async {
        guard reached >= 3, !isFinishing else { return }
        isFinishing = true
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
