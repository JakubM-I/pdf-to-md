import AppKit
import PDFKit
import Testing
@testable import PDFToMarkdownCore

@Suite struct ImageTests {
    private func placements(rotation: Int = 0, _ draw: @escaping (SamplePDF) -> Void) throws -> ([ImagePlacement], PDFPage) {
        let url = try SamplePDF.make(rotation: rotation, pages: [draw])
        defer { try? FileManager.default.removeItem(at: url) }
        let document = try #require(PDFDocument(data: Data(contentsOf: url)))
        let page = try #require(document.page(at: 0))
        // Strona nie trzyma dokumentu, a bez niego się nie narysuje.
        objc_setAssociatedObject(page, "document", document, .OBJC_ASSOCIATION_RETAIN)
        return (PDFImageReader.placements(on: page), page)
    }

    @Test func findsImageAndCutsItOut() throws {
        let (images, page) = try placements {
            $0.text("Nad obrazem", top: 60)
            $0.image(CGRect(x: 100, y: 200, width: 200, height: 100))
        }
        #expect(images.count == 1)
        let image = try #require(images.first)
        #expect(abs(image.box.minX - 100) < 1 && abs(image.box.minY - 542) < 1 && abs(image.box.width - 200) < 1)
        #expect(abs(image.scale - 2) < 0.1)
        let data = try #require(PDFImageReader.data(of: image, on: page))
        let bitmap = try #require(NSBitmapImageRep(data: data))
        #expect(bitmap.pixelsWide == 400 && bitmap.pixelsHigh == 200)
        #expect(try #require(bitmap.colorAt(x: 50, y: 100)).redComponent > 0.8)
        #expect(try #require(bitmap.colorAt(x: 350, y: 100)).blueComponent > 0.8)
    }

    @Test func followsPageRotation() throws {
        let (images, page) = try placements(rotation: 90) { $0.image(CGRect(x: 100, y: 200, width: 200, height: 100)) }
        let image = try #require(images.first)
        #expect(abs(image.box.width - 100) < 1 && abs(image.box.height - 200) < 1)
        // Po obrocie w prawo lewa, czerwona część jest u góry.
        let data = try #require(PDFImageReader.data(of: image, on: page))
        let bitmap = try #require(NSBitmapImageRep(data: data))
        #expect(try #require(bitmap.colorAt(x: bitmap.pixelsWide / 2, y: 20)).redComponent > 0.8)
        #expect(try #require(bitmap.colorAt(x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh - 20)).blueComponent > 0.8)
    }

    @Test func skipsIconsAndScans() throws {
        #expect(try placements { $0.image(CGRect(x: 50, y: 50, width: 16, height: 16)) }.0.isEmpty)
        #expect(try placements { $0.image(CGRect(origin: .zero, size: SamplePDF.size)) }.0.isEmpty)
        // Skan pocięty na paski.
        #expect(try placements { page in
            for strip in 0..<4 { page.image(CGRect(x: 0, y: CGFloat(strip) * 210.5, width: 595, height: 210.5)) }
        }.0.isEmpty)
    }

    @Test func respectsRectangularClipping() throws {
        let (images, _) = try placements {
            $0.context.saveGState()
            $0.context.clip(to: CGRect(x: 100, y: 542, width: 100, height: 100))
            $0.image(CGRect(x: 100, y: 200, width: 200, height: 100))
            $0.context.restoreGState()
        }
        #expect(abs(try #require(images.first).box.width - 100) < 1)
    }

    @Test func removesLogoRepeatedOnPages() {
        let logo = ImagePlacement(box: CGRect(x: 50, y: 750, width: 100, height: 40), scale: 2, isPhoto: false)
        let picture = ImagePlacement(box: CGRect(x: 50, y: 300, width: 300, height: 200), scale: 2, isPhoto: true)
        let pages = [0: [logo], 1: [logo, picture], 2: [logo], 3: []]
        #expect(PDFImageReader.removeRepeated(from: pages) == [0: [], 1: [picture], 2: [], 3: []])
        #expect(PDFImageReader.removeRepeated(from: [0: [logo], 1: [logo]]) == [0: [logo], 1: [logo]])
    }

    @Test func ordersImagesSideBySideFromLeft() {
        let images = [(300, 510), (50, 500), (50, 200), (180, 495)].map { x, y in
            ImagePlacement(box: CGRect(x: x, y: y, width: 100, height: 80), scale: 1, isPhoto: false)
        }
        #expect(PDFImageReader.readingOrder(images).map(\.box.minX) == [50, 180, 300, 50])
    }

    @Test func placesImagesInReadingOrderAndInCells() {
        func line(_ text: String, x: CGFloat, y: CGFloat) -> TextLine {
            TextLine(text: text, box: CGRect(x: x, y: y, width: 60, height: 11), fontSize: 11)
        }
        let cells = [0, 1].map { row in [0, 1].map { CGRect(x: 50 + $0 * 100, y: 130 - row * 50, width: 90, height: 45) } }
        let table = LayoutRegion.table(CGRect(x: 50, y: 80, width: 190, height: 95), rows: cells)
        let lines = [line("Nad.", x: 50, y: 400), line("Pod.", x: 50, y: 200), line("A", x: 50, y: 140), line("B", x: 150, y: 140), line("C", x: 50, y: 90)]
        let images = [
            (box: CGRect(x: 50, y: 250, width: 200, height: 100), link: "![Obraz 1](_assets/1.png)"),
            (box: CGRect(x: 155, y: 85, width: 30, height: 30), link: "![Obraz 2](_assets/2.png)"),
        ]
        let blocks = PageLayout.blocks(lines: lines, regions: [.paragraph(lines[0].box), .paragraph(lines[1].box), table], images: images)
        func text(_ options: ConversionOptions) -> String { MarkdownWriter(pages: [blocks], options: options).markdown(for: blocks) }
        #expect(text(.init()) == """
        Nad.

        ![Obraz 1](_assets/1.png)

        Pod.

        | A | B |
        | --- | --- |
        | C | ![Obraz 2](_assets/2.png) |
        """)
        #expect(text(.init(tables: .html)).hasSuffix("""
        <table>
          <tr><th>A</th><th>B</th></tr>
          <tr><td>C</td><td><img src="_assets/2.png" alt="Obraz 2"></td></tr>
        </table>
        """))
    }

    @Test func escapesHTMLCells() {
        let blocks = [PageBlock.table([["a<b", "R&D"]])]
        #expect(MarkdownWriter(pages: [blocks], options: .init(tables: .html)).markdown(for: blocks)
            == "<table>\n  <tr><th>a&lt;b</th><th>R&amp;D</th></tr>\n</table>")
    }

    @Test func exportsImagesNextToMarkdown() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let images = [1, 2].map { ExtractedImage(name: "strona-1-obraz-\($0).png", data: Data([UInt8($0)])) }
        // Użytkownik usunął z tekstu drugi obraz.
        let document = MarkdownExporter.Document(name: "Umowa (nowa) ą", markdown: "![Obraz 1](_assets/strona-1-obraz-1.png)", images: images)
        for (policy, name) in [(MarkdownExporter.ConflictPolicy.keepBoth, "Umowa (nowa) ą"), (.keepBoth, "Umowa (nowa) ą 2"), (.replace, "Umowa (nowa) ą")] {
            let url = try #require(MarkdownExporter().export([document], to: folder, onConflict: policy).first)
            #expect(url.lastPathComponent == "\(name).md")
            let text = try String(contentsOf: url, encoding: .utf8)
            let link = try #require(text.firstMatch(of: /\(([^)]+)\)/)).1
            #expect(!link.contains(" ") && !link.contains("("))
            let target = folder.appending(path: try #require(String(link).removingPercentEncoding))
            #expect(try Data(contentsOf: target) == Data([1]))
            #expect(try FileManager.default.contentsOfDirectory(atPath: target.deletingLastPathComponent().path) == ["strona-1-obraz-1.png"])
        }
    }
}
