import Testing
@testable import PDFToMarkdownCore

@Suite struct PageSelectionTests {
    @Test func parsesPagesAndRanges() {
        #expect(PageSelection(parsing: "1-3, 5", pageCount: 5) == .indices([0, 1, 2, 4]))
        #expect(PageSelection(parsing: "2 – 2", pageCount: 5) == .indices([1]))
    }

    @Test(arguments: ["", "0", "6", "3-1", "1,,2", "a", "2-99999999999999999999"])
    func rejectsInvalidText(_ text: String) {
        #expect(PageSelection(parsing: text, pageCount: 5) == nil)
    }

    @Test func resolvesInDocumentOrder() {
        #expect(PageSelection.all.resolved(pageCount: 3) == [0, 1, 2])
        #expect(PageSelection.indices([4, 0, 9]).resolved(pageCount: 5) == [0, 4])
    }

    @Test func writesCompactText() {
        #expect(PageSelection.indices([4, 0, 1, 2]).text == "1-3, 5")
    }
}
