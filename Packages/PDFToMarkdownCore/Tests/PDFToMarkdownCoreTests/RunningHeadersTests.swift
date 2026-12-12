import Testing
@testable import PDFToMarkdownCore

@Suite struct RunningHeadersTests {
    @Test func removesRepeatedHeaderAndPageNumber() {
        let pages = (1...4).map { "Raport roczny\nTreść \("abcd".prefix($0))\nStrona \($0) z 4" }
        #expect(RunningHeaders.remove(from: pages) == ["Treść a", "Treść ab", "Treść abc", "Treść abcd"])
    }

    @Test func keepsTextInShortDocuments() {
        let pages = ["Umowa\nA", "Umowa\nB"]
        #expect(RunningHeaders.remove(from: pages) == pages)
    }

    @Test func keepsNumbersUnrelatedToPage() {
        let pages = ["Suma 10\nx\ny", "Suma 25\nz\nw", "Suma 7\nq\nr"]
        #expect(RunningHeaders.remove(from: pages) == pages)
    }

    @Test func keepsRepeatedLineInsidePage() {
        let pages = ["a\nb\nUwaga\nc\nd", "e\nf\nUwaga\ng\nh", "i\nj\nUwaga\nk\nl"]
        #expect(RunningHeaders.remove(from: pages) == pages)
    }
}
