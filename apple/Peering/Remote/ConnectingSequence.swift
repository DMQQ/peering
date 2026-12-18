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
            ConnectingStage(wallpaper: wallpaper, screenDim: isFinishing ? 0 : 0.3, flash: flash,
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
        if notice?.isFailure == true, !isFinishing {
            ConnectingFailureMark()
        } else {
            ConnectProgressMark(stage: reached, isComplete: isFinishing, diameter: (loaderSize ?? 34) + 14)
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
        // After the ring has closed and the check has begun, so the light lands on the finished mark.
        withAnimation(.easeOut(duration: 0.1).delay(0.3)) { flash = 0.35 }
        withAnimation(.easeOut(duration: 0.35).delay(0.4)) { flash = 0 }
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
