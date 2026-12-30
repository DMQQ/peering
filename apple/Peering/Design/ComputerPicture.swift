import SwiftUI

/// A host drawn large as the computer it is, with `screen` on its display: ``MacDrawing`` for a current MacBook, ``ComputerDrawing`` for the rest.
struct ComputerPicture<Screen: View>: View {
    let frame: ComputerFrame
    /// The display's width on a MacBook. The others are drawn as wide overall.
    let displayWidth: CGFloat
    var showsLogo = true
    @ViewBuilder var screen: () -> Screen

    var body: some View {
        if frame == .macBook {
            MacDrawing(displayHeight: displayWidth / MacStageMetrics.aspect, screen: screen)
        } else {
            ComputerDrawing(frame: frame, width: ComputerPictureMetrics.width(displayWidth: displayWidth), showsLogo: showsLogo, screen: screen)
                .shadow(color: .black.opacity(0.62), radius: 26, y: 16)
        }
    }
}

enum ComputerPictureMetrics {
    static func width(displayWidth: CGFloat) -> CGFloat {
        displayWidth * ComputerFrame.canvas.width / ComputerFrame.macBookScreenWidth
    }

    /// The whole drawing's size, and where in it ``ComputerFrame/focus`` lies.
    static func layout(of frame: ComputerFrame, displayWidth: CGFloat) -> (size: CGSize, focus: CGRect) {
        guard frame == .macBook else {
            let unit = displayWidth / ComputerFrame.macBookScreenWidth
            let focus = frame.focus
            return (
                CGSize(width: ComputerFrame.canvas.width * unit, height: ComputerFrame.canvas.height * unit),
                CGRect(x: focus.minX * unit, y: focus.minY * unit, width: focus.width * unit, height: focus.height * unit)
            )
        }
        let bezel = displayWidth * MacStageMetrics.bezel
        let lidWidth = displayWidth + bezel * 2
        let height = displayWidth / MacStageMetrics.aspect
        let size = CGSize(width: lidWidth * MacStageMetrics.baseOverhang, height: height + bezel * 2 + lidWidth * MacStageMetrics.baseHeight)
        return (size, CGRect(x: (size.width - displayWidth) / 2, y: bezel, width: displayWidth, height: height))
    }
}

extension EnvironmentValues {
    /// What the host on screen is drawn as.
    @Entry var computerFrame = ComputerFrame.macBook
}
