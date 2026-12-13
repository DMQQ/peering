import Testing

@testable import PeeringKit

@Suite("What a long press on a Mac file shows")
struct FilePeekTests {
    @Test("pictures, PDFs, code and plain text show what is in them", arguments: [
        "photo.HEIC", "diagram.svg", "report.pdf", "notes.md", "main.swift", "data.csv", "Makefile", ".zshrc",
    ])
    func drawable(name: String) {
        #expect(FilePeek.of(name: name, isDirectory: false) == .contents)
    }

    @Test("media, archives, apps and office documents show a card instead of a download", arguments: [
        "clip.mov", "song.mp3", "backup.zip", "letter.docx", "budget.xlsx", "slides.key", "tool.bin",
    ])
    func card(name: String) {
        #expect(FilePeek.of(name: name, isDirectory: false) == .card)
    }

    @Test("a folder is never peeked into")
    func folder() {
        #expect(FilePeek.of(name: "Projects", isDirectory: true) == .card)
    }
}
