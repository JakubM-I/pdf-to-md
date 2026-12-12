import Foundation
import Testing
@testable import PDFToMarkdownCore

/// Maszyny w GitHub Actions: na macOS 27 rozpoznawanie tekstu Vision zgłasza tam błąd, a na macOS 26
/// gubi całe linie skanu. Poza maszyną wirtualną żaden test nie jest pomijany.
private enum Machine {
    static let isVirtual: Bool = {
        var value: Int32 = 0, size = MemoryLayout<Int32>.size
        return sysctlbyname("kern.hv_vmm_present", &value, &size, nil, 0) == 0 && value == 1
    }()

    static func canRecognizeText() async -> Bool {
        guard isVirtual else { return true }
        guard let url = try? SamplePDF.make(scan: true, pages: [{ $0.text("Tekst", size: 20, top: 100) }]) else { return false }
        defer { try? FileManager.default.removeItem(at: url) }
        return await (try? VisionEngine().convert(url, options: .init())) != nil
    }
}

/// Pełna konwersja z prawdziwym modelem Vision. Pierwsze uruchomienie wczytuje model i trwa dłużej.
@Suite(.serialized) struct VisionEngineTests {
    private let engine = VisionEngine()

    private static let lake = "Pomiary prowadzono od kwietnia do września na trzech jeziorach, zawsze o tej samej porze dnia."

    private static func report(_ page: SamplePDF) {
        page.text("Raport o jakości wody", size: 24, bold: true, top: 60)
        page.text("Zażółć gęślą jaźń to zdanie testowe, które sprawdza polskie znaki. " + lake, top: 110)
        page.text("Metoda badań", size: 16, bold: true, top: 170)
        page.text("Zakres prac obejmował:", top: 200)
        page.text("•  pobranie próbek z trzech jezior,\n•  analizę laboratoryjną w ciągu doby,\n•  opracowanie wyników.", x: 75, top: 225)
        page.text("Kolejność działań:", top: 300)
        page.text("1.  Przygotowanie sprzętu\n2.  Pobór próbek\n3.  Transport do laboratorium", x: 75, top: 325)
        page.text("Lewa kolumna. " + lake + " " + lake, top: 420, width: 225)
        page.text("Prawa kolumna. " + lake + " " + lake, x: 310, top: 420, width: 225)
        page.table([["Jezioro", "Odczyn", "Temperatura"], ["Duże", "7,2", "18,4"], ["Małe", "6,9", "19,1"]], top: 600)
    }

    private static let expected = """
    # Raport o jakości wody

    Zażółć gęślą jaźń to zdanie testowe, które sprawdza polskie znaki. \(lake)

    ## Metoda badań

    Zakres prac obejmował:

    - pobranie próbek z trzech jezior,
    - analizę laboratoryjną w ciągu doby,
    - opracowanie wyników.

    Kolejność działań:

    1. Przygotowanie sprzętu
    2. Pobór próbek
    3. Transport do laboratorium

    Lewa kolumna. \(lake) \(lake)

    Prawa kolumna. \(lake) \(lake)

    | Jezioro | Odczyn | Temperatura |
    | --- | --- | --- |
    | Duże | 7,2 | 18,4 |
    | Małe | 6,9 | 19,1 |
    """

    private func convert(_ url: URL, _ options: ConversionOptions = .init()) async throws -> String {
        defer { try? FileManager.default.removeItem(at: url) }
        return try await engine.convert(url, options: options).markdown
    }

    @Test(.enabled("Vision nie działa na tej maszynie") { await Machine.canRecognizeText() })
    func convertsDigitalPageExactly() async throws {
        #expect(try await convert(SamplePDF.make(pages: [Self.report])) == Self.expected)
    }

    @Test(arguments: [90, 180, 270]) func convertsRotatedPage(rotation: Int) async throws {
        // Obrócona strona ma treść bokiem, więc sprawdzamy tylko, że tekst nie ginie.
        let markdown = try await convert(SamplePDF.make(rotation: rotation, pages: [Self.report]))
        for word in ["Raport o jakości wody", "opracowanie wyników", "Temperatura", "19,1"] {
            #expect(markdown.contains(word))
        }
    }

    @Test(.disabled(if: Machine.isVirtual, "OCR na maszynie wirtualnej gubi linie"))
    func readsScanWithStructure() async throws {
        let markdown = try await convert(SamplePDF.make(scan: true, pages: [Self.report]))
        // OCR myli pojedyncze znaki, więc porównujemy układ, a nie litery.
        let shape = { (text: String) in
            text.components(separatedBy: "\n").map { line in
                line.isEmpty ? "" : line.hasPrefix("|") ? "|" : line.hasPrefix("#") ? String(line.prefix { $0 == "#" })
                    : line.hasPrefix("- ") ? "-" : line.firstMatch(of: #/^\d\. /#) != nil ? "1." : "tekst"
            }
        }
        #expect(shape(markdown) == shape(Self.expected), "\(markdown)")
        #expect(markdown.contains("Raport o jakości wody"))
    }

    @Test(.enabled("Vision nie działa na tej maszynie") { await Machine.canRecognizeText() })
    func respectsOCRMode() async throws {
        let scan = { try SamplePDF.make(scan: true, pages: [{ $0.text("Protokół zebrania mieszkańców", size: 20, top: 100) }]) }
        #expect(try await convert(scan(), ConversionOptions(ocr: .never)) == "")
        #expect(try await convert(scan()).contains("zebrania"))
        let digital = try SamplePDF.make(pages: [{ $0.text("Tekst cyfrowy dokumentu", size: 20, top: 100) }])
        #expect(try await convert(digital, ConversionOptions(ocr: .always)).contains("dokumentu"))
    }

    @Test(.enabled("Vision nie działa na tej maszynie") { await Machine.canRecognizeText() })
    func returnsNothingForBlankPage() async throws {
        #expect(try await convert(SamplePDF.make(pages: [{ (_: SamplePDF) in }])) == "")
    }
}
