import Foundation

/// Set on the stream as a minimum interval and on the encoder as its timeline; an enum keeps them the same number.
/// No 120: it saves about 4 ms of capture wait on average, needs a display faster than 60 Hz on both the Mac and the phone, and doubles what is encoded and sent. A 120 stored by an earlier build reads as `.sixty`.
enum CaptureFrameRate: Int, CaseIterable, Sendable {
    case thirty = 30
    case sixty = 60
}
