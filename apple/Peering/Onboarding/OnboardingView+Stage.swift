import PeeringKit
import StoreKit
import SwiftUI
import UIKit

extension OnboardingView {
    // MARK: - The stage

    /// The plans page has no device to size, so its words are not held to the shared height.
    ///
    /// Every page holds its words to the tallest block any page has. A paged `TabView` builds only neighbours, so measuring pages as they are visited gave a new answer on every swipe and a device that changed size; all blocks are measured in one hidden background stack (hidden, not removed, so it still has a height).
    static var measuredPages: [Page] {
        Self.pages.filter { $0.content.wordsAreHeld }
    }

    var wordsRuler: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(Self.measuredPages.enumerated()), id: \.offset) { _, page in
                VStack(alignment: .leading, spacing: 18) {
                    Text(page.title)
                        .font(DisplayFont.display(.largeTitle))
                        .tracking(-1)

                    if page.content.wordsAreHeld {
                        Text(page.body)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        // The download row is left out: it is on one page, and holding every page to its height left the others a gap above the buttons.
        // The pages' own padding, so that every body here wraps at the width it wraps at there.
        .padding(.horizontal, 22)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
            tallestWords = max(tallestWords, height)
        }
        .hidden()
        .accessibilityHidden(true)
        // Drawn only for its height: a hidden view still takes taps, and these sit behind the pages.
        .allowsHitTesting(false)
    }

    /// The whole path, not the host: `getpeering.app` alone lands a tap further from the file, and the copy button must copy what is written.
    var downloadLink: some View {
        HStack(spacing: 4) {
            Link(destination: PeeringSite.download) {
                HStack(spacing: 12) {
                    Text("getpeering.app/download")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(ColorPalette.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)

                    Spacer(minLength: 8)

                    Image(systemName: "arrow.up.right")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .padding(.leading, 16)
                .padding(.trailing, 4)
                .padding(.vertical, 13)
                .contentShape(Rectangle())
            }
            .buttonStyle(RailButtonStyle(scale: 0.98))
            .accessibilityLabel("Download Peering for Mac from getpeering.app")

            copyAddress
        }
        .padding(.trailing, 10)
        .rowSurface()
    }

    var copyAddress: some View {
        Button {
            UIPasteboard.general.string = "getpeering.app/download"
            addressCopied = true
            Task {
                try? await Task.sleep(for: .seconds(2))
                addressCopied = false
            }
        } label: {
            Image(systemName: addressCopied ? "checkmark" : "doc.on.doc")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(addressCopied ? ColorPalette.ink : .secondary)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(RailButtonStyle(scale: 0.94))
        .accessibilityLabel(addressCopied ? "Address copied" : "Copy the download address")
    }

    var stage: some View {
        GeometryReader { proxy in
            let laid = stageLayout(in: proxy.size)

            ZStack {
                if case .mac = Self.pages[index].device {
                    MacDrawing(displayHeight: laid.macDisplay ?? 1) { deviceScreen }
                        .offset(laid.macOffset)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }

                if !isPlansPage {
                    PhoneStage { phoneScreen }
                        .scaleEffect(laid.phoneScale, anchor: .center)
                        .offset(laid.phoneOffset)
                        .allowsHitTesting(false)
                        .transition(.opacity.animation(.easeOut(duration: 0.14)))
                }
            }
            // Fills its box: a `GeometryReader` places content at the top leading corner.
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay {
                FloatingChips(chips: Self.pages[index].chips)
                    .id(index)
                    .transition(.opacity.animation(.easeOut(duration: 0.14)))
            }
        }
        .frame(height: stageHeight)
        .padding(.horizontal, 22)
        .animation(Motion.settle, value: index)
    }

    func stageLayout(in box: CGSize) -> StageLayout {
        // The phone alone is the size the drawing is built at; the pair's phone is smaller, so scaling up from it would blur.
        let alone = PhoneStageMetrics.screenHeight(in: box) * PhoneStageMetrics.aspect

        var laid = StageLayout()
        guard case .mac = Self.pages[index].device else { return laid }

        let parts = MacAndPhoneMetrics.parts
        let displayHeight = MacAndPhoneMetrics.displayHeight(in: box)
        let display = displayHeight * MacStageMetrics.aspect

        let macWidth = display * parts.macWidth
        let macHeight = display * parts.macHeight
        let macColumn = display * parts.macColumn
        let pairWidth = display * parts.width
        let pairHeight = display * parts.height

        laid.macDisplay = displayHeight
        laid.macOffset = CGSize(
            width: -pairWidth / 2 + macWidth / 2,
            height: pairHeight / 2 - macColumn + macHeight / 2
        )

        laid.phoneScale = display * MacAndPhoneMetrics.phoneScreen / alone
        laid.phoneOffset = CGSize(
            width: pairWidth / 2 - display * parts.phoneWidth / 2,
            height: pairHeight / 2 - display * parts.phoneHeight / 2
        )
        return laid
    }

    struct StageLayout {
        var macDisplay: CGFloat?
        var macOffset: CGSize = .zero

        var phoneScale: CGFloat = 1
        var phoneOffset: CGSize = .zero
    }

    var deviceScreen: some View {
        screen(for: index)
            .id(index)
            .transition(.opacity)
    }

    /// The pair's companion and the second page's screenshot are both `AppConnect`, so the picture does not change as the phone grows out of the pair.
    @ViewBuilder
    var phoneScreen: some View {
        if case .mac(let companion) = Self.pages[index].device {
            companionScreen(companion)
        } else {
            deviceScreen
        }
    }

    @ViewBuilder
    var tabletScreen: some View {
        switch Self.pages[index].content {
        case .feature(let icon, let screenshot, let tabletScreenshot):
            picture(icon: icon, screenshot: tabletScreenshot ?? screenshot)
                .id(index)
                .transition(.opacity)
        case .notification:
            NotificationBanner()
                .id(index)
                .transition(.opacity)
        case .plans:
            Color.black
        }
    }

    @ViewBuilder
    func screen(for offset: Int) -> some View {
        switch Self.pages[offset].content {
        case .feature(let icon, let screenshot, _):
            picture(icon: icon, screenshot: screenshot)

        case .notification:
            NotificationBanner()

        case .plans:
            // Never drawn, the last page takes the device away, but the switch has to answer.
            Color.black
        }
    }

    @ViewBuilder
    func companionScreen(_ screenshot: String) -> some View {
        picture(icon: "iphone", screenshot: screenshot)
            .id(screenshot)
            .transition(.opacity)
    }

    @ViewBuilder
    func picture(icon: String, screenshot: String?) -> some View {
        if let screenshot, UIImage(named: screenshot) != nil {
            Image(screenshot)
                .resizable()
                .scaledToFill()
        } else {
            placeholder(icon)
        }
    }

    func placeholder(_ symbol: String) -> some View {
        ZStack {
            Color.black

            Circle()
                .fill(
                    RadialGradient(
                        colors: [.white.opacity(0.13), .clear],
                        center: .center,
                        startRadius: 0,
                        endRadius: 62
                    )
                )

            Image(systemName: symbol)
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(ColorPalette.ink)
        }
    }
}
