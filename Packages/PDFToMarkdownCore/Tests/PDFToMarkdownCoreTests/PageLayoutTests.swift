import CoreGraphics
import Testing
@testable import PDFToMarkdownCore

@Suite struct PageLayoutTests {
    private func line(_ text: String, x: CGFloat = 50, y: CGFloat, width: CGFloat = 200, size: CGFloat = 11, bold: Bool = false) -> TextLine {
        TextLine(text: text, box: CGRect(x: x, y: y, width: width, height: size), fontSize: size, isBold: bold)
    }

    private func markdown(_ lines: [TextLine], _ regions: [LayoutRegion], options: ConversionOptions = .init()) -> String {
        let blocks = PageLayout.blocks(lines: lines, regions: regions)
        return MarkdownWriter(pages: [blocks], options: options).markdown(for: blocks)
    }

    @Test func readsColumnsInRegionOrder() {
        let left = CGRect(x: 50, y: 90, width: 200, height: 40), right = CGRect(x: 300, y: 90, width: 200, height: 40)
        let lines = [line("lewa a", y: 115), line("prawa a", x: 300, y: 115), line("lewa b", y: 100), line("prawa b", x: 300, y: 100)]
        #expect(markdown(lines, [.paragraph(left), .paragraph(right)]) == "lewa a lewa b\n\nprawa a prawa b")
    }

    @Test func derivesHeadingLevelsFromFontSizes() {
        let lines = [
            line("Tytuł", y: 300, size: 24), line("Rozdział", y: 260, size: 16),
            line("Zwykły tekst, którego jest w dokumencie najwięcej.", y: 230),
            line("Wyróżniony śródtytuł", y: 200, bold: true), line("Dalszy zwykły tekst akapitu.", y: 170),
        ]
        #expect(markdown(lines, lines.map { .paragraph($0.box) }) == """
        # Tytuł

        ## Rozdział

        Zwykły tekst, którego jest w dokumencie najwięcej.

        ### Wyróżniony śródtytuł

        Dalszy zwykły tekst akapitu.
        """)
    }

    @Test func splitsHeadingMergedWithParagraph() {
        let lines = [line("Rozdział", y: 130, size: 16), line("Treść pod spodem, dłuższa od nagłówka.", y: 110)]
        #expect(markdown(lines, [.paragraph(CGRect(x: 50, y: 100, width: 200, height: 50))])
            == "# Rozdział\n\nTreść pod spodem, dłuższa od nagłówka.")
    }

    @Test func formatsNestedAndNumberedLists() {
        let items = (0..<5).map { CGRect(x: 50, y: 200 - CGFloat($0) * 20, width: 250, height: 14) }
        let lines = [
            line("1. Pierwszy punkt prze-", y: 200), line("2. Drugi", y: 180), line("•", x: 70, y: 160, width: 5),
            line("zagnieżdżony", x: 80, y: 160), line("a) litera", x: 70, y: 140), line("3. Trzeci", y: 120),
        ]
        let region = LayoutRegion.list(CGRect(x: 50, y: 115, width: 250, height: 100), items: items)
        #expect(markdown(lines, [region]) == """
        1. Pierwszy punkt prze-
        2. Drugi
            - zagnieżdżony
            - a) litera
        3. Trzeci
        """)
    }

    @Test func formatsTableAndEscapesPipes() {
        let rows = [0, 1].map { row in [0, 1].map { CGRect(x: 50 + $0 * 100, y: 120 - row * 20, width: 90, height: 14) } }
        let lines = [line("A|B", y: 120, width: 40), line("C", x: 150, y: 120, width: 40), line("1", y: 100, width: 10)]
        #expect(markdown(lines, [.table(CGRect(x: 50, y: 95, width: 200, height: 45), rows: rows)])
            == "| A\\|B | C |\n| --- | --- |\n| 1 |  |")
    }

    @Test func keepsLinesOutsideRegions() {
        let region = CGRect(x: 50, y: 100, width: 200, height: 12)
        let lines = [line("nad", y: 200), line("w środku", y: 100), line("pod", y: 20), line("nad dalej", y: 187)]
        #expect(markdown(lines, [.paragraph(region)]) == "nad nad dalej\n\nw środku\n\npod")
        #expect(markdown([line("sam", y: 10)], []) == "sam")
    }

    /// Układ z macOS 26, gdzie Vision pominął lewą kolumnę i część prawej.
    @Test func keepsColumnsApartWhenRegionsAreMissing() {
        let left = (0..<4).map { line("lewa \($0)", x: 60, y: 408 - CGFloat($0) * 14) }
        let right = (0..<4).map { line("prawa \($0)", x: 310, y: 408 - CGFloat($0) * 14) }
        let top = line("Nad kolumnami.", x: 60, y: 459, width: 450), bottom = line("Pod kolumnami.", x: 60, y: 300, width: 450)
        let expected = "Nad kolumnami.\n\nlewa 0 lewa 1 lewa 2 lewa 3\n\nprawa 0 prawa 1 prawa 2 prawa 3\n\nPod kolumnami."
        let lines = [top] + left + right + [bottom]
        let partOfRight = LayoutRegion.paragraph(right[0].box.union(right[1].box)), partOfLeft = LayoutRegion.paragraph(left[0].box.union(left[1].box))
        let outer = [LayoutRegion.paragraph(top.box), .paragraph(bottom.box)]
        for found in [[partOfRight], [partOfLeft], [partOfLeft, partOfRight], []] {
            #expect(markdown(lines, [outer[0]] + found + [outer[1]]) == expected)
        }
        #expect(markdown(lines, []) == expected)
    }

    /// Układ typowej faktury: tabela bez ramek, pod nią podsumowanie, a obok nic.
    @Test func findsTablesWithoutBorders() {
        let lines = [
            line("Nazwa", x: 30, y: 440, width: 40, size: 8), line("Ilość", x: 395, y: 440, width: 20, size: 8),
            line("Cena", x: 440, y: 440, width: 30, size: 8), line("Kwota", x: 550, y: 440, width: 30, size: 8),
            line("Abonament miesięczny", x: 30, y: 418, width: 158), line("1", x: 403, y: 418, width: 4),
            line("18,70", x: 444, y: 418, width: 28), line("[1]", x: 472, y: 424, width: 6, size: 6), line("18,70 zł", x: 552, y: 418, width: 28),
            line("sierpień", x: 30, y: 405, width: 60),
            line("Suma", x: 305, y: 370, width: 35), line("18,70 zł", x: 552, y: 370, width: 28),
            line("Do zapłaty", x: 305, y: 355, width: 50), line("18,70 zł", x: 552, y: 355, width: 28),
            line("Uwagi pod tabelą.", x: 30, y: 300), line("Nabywca nad tabelą.", x: 250, y: 560),
        ]
        let regions = [LayoutRegion.paragraph(lines[0].box), .paragraph(lines[4].box), .paragraph(lines[14].box), .paragraph(lines[15].box)]
        for found in [regions, []] {
            #expect(markdown(lines, found) == """
            Nabywca nad tabelą.

            | Nazwa | Ilość | Cena | Kwota |
            | --- | --- | --- | --- |
            | Abonament miesięczny sierpień | 1 | 18,70[1] | 18,70 zł |

            | Suma | 18,70 zł |
            | --- | --- |
            | Do zapłaty | 18,70 zł |

            Uwagi pod tabelą.
            """)
        }
    }

    @Test func keepsProseColumnsOutOfTables() {
        let prose = "Zwykłe zdanie w wąskiej szpalcie"
        let lines = [0, 1, 2].flatMap { column in [0, 1, 2].map { line(prose, x: 50 + CGFloat(column) * 170, y: 200 - CGFloat($0) * 14, width: 150) } }
        #expect(!markdown(lines, []).contains("|"))
        // Dwa adresy obok siebie to też nie tabela.
        let addresses = [line("Sprzedawca", y: 100), line("Nabywca", x: 300, y: 100), line("ul. Długa 1", y: 86), line("ul. Krótka 2", x: 300, y: 86)]
        #expect(!markdown(addresses, []).contains("|"))
    }

    @Test func joinsLabelWithValueInTheSameRow() {
        let lines = [line("Data wystawienia", y: 100, width: 60), line("1 sierpnia", x: 130, y: 100, width: 50), line("Termin", y: 80, width: 40)]
        #expect(markdown(lines, lines.map { .paragraph($0.box) }) == "Data wystawienia 1 sierpnia\n\nTermin")
    }

    @Test func keepsContinuationInsideLastListItem() {
        let items = [line("• Pierwszy", y: 100), line("• Drugi punkt jest", y: 86), line("dłuższy.", x: 56, y: 72), line("Po liście.", y: 58)]
        let list = LayoutRegion.list(CGRect(x: 50, y: 86, width: 200, height: 25), items: [items[0].box, items[1].box])
        for rest in [[LayoutRegion.paragraph(items[2].box), .paragraph(items[3].box)], []] {
            #expect(markdown(items, [list] + rest) == "- Pierwszy\n- Drugi punkt jest dłuższy.\n\nPo liście.")
        }
    }

    @Test func removesPageNumberFromSinglePage() {
        let lines = [line("Treść dokumentu", y: 400), line("Strona 2 ma ważny opis", y: 60), line("www.przyklad.pl", y: 30), line("Strona 1 z 1", x: 400, y: 30)]
        #expect(RunningHeaders.remove(from: [0: lines])[0]?.map(\.text) == ["Treść dokumentu", "Strona 2 ma ważny opis", "www.przyklad.pl"])
    }

    @Test func joinsParagraphContinuedInNextColumn() {
        let lines = [line("Próbki pobie-", y: 100), line("rano rano.", x: 300, y: 200), line("Nowy akapit.", x: 300, y: 150), line("od małej", x: 300, y: 100)]
        #expect(markdown(lines, lines.map { .paragraph($0.box) }) == "Próbki pobierano rano.\n\nNowy akapit.\n\nod małej")
    }

    @Test func keepsLineBreaksWhenAsked() {
        let lines = [line("pierwsza", y: 115), line("druga", y: 100)]
        let options = ConversionOptions(unwrapHardLineBreaks: false)
        #expect(markdown(lines, [.paragraph(CGRect(x: 50, y: 95, width: 200, height: 40))], options: options) == "pierwsza\ndruga")
    }

    @Test func removesRunningHeadersByPosition() {
        let pages = Dictionary(uniqueKeysWithValues: (0..<4).map { page in
            (page, [line("Strona \(page + 1)", y: 10), line("Treść \("abcd".prefix(page + 1))", y: 100), line("Raport", y: 300), line("\("klmn".prefix(page + 1)) wyżej", y: 200), line("\("opqr".prefix(page + 1)) niżej", y: 60)])
        })
        let result = RunningHeaders.remove(from: pages)
        #expect(result[1]?.map(\.text) == ["kl wyżej", "Treść ab", "op niżej"])
    }
}
