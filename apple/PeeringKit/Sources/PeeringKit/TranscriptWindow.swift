import Foundation

/// How many of a long conversation's rows are built, newest first: the screen opens at the bottom, and a bottom-anchored lazy stack has to measure every row above its anchor, so a conversation of thousands opened as slowly as it was long. Older rows are revealed a page at a time as the reader reaches the top. A page is about one and a half screens of rows.
public struct TranscriptWindow: Equatable, Sendable {
    /// The shortest a row is on a phone, so the count errs towards building a few more than a screen and a half rather than leaving the top of it empty.
    static let shortestRowHeight: Double = 56
    static let screensPerPage = 1.5
    static let defaultPageRows = 24

    public private(set) var pageRows = defaultPageRows

    /// Nil until the first look fixes it, so rows that arrive later extend the end of the window and never move its start.
    private var hiddenRows: Int?

    public init() {}

    public static func pageRows(forScreenHeight height: Double) -> Int {
        max(12, Int((height * screensPerPage / shortestRowHeight).rounded(.up)))
    }

    /// How many of the oldest rows are left out of `total`.
    public func hidden(of total: Int) -> Int {
        min(hiddenRows ?? max(0, total - pageRows), max(0, total))
    }

    /// Sizes pages to the screen and pins the start of the window to what the first look shows.
    public mutating func fit(screenHeight: Double, total: Int) {
        pageRows = Self.pageRows(forScreenHeight: screenHeight)
        hiddenRows = max(0, total - pageRows)
    }

    /// Brings one more page of older rows in.
    public mutating func revealOlder(total: Int) {
        hiddenRows = max(0, hidden(of: total) - pageRows)
    }
}
