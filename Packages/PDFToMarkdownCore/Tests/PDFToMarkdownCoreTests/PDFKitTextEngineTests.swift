import AppKit
import PDFKit
import Testing
@testable import PDFToMarkdownCore

@Suite struct PDFKitTextEngineTests {
    private let engine = PDFKitTextEngine()

    /// Tworzy PDF z podanym tekstem na kolejnych stronach.
    private func makePDF(_ pages: [String], password: String? = nil) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).pdf")
        var box = CGRect(x: 0, y: 0, width: 400, height: 400)
        let info = password.map { [kCGPDFContextUserPassword: $0, kCGPDFContextOwnerPassword: $0] as CFDictionary }
        let context = try #require(CGContext(url as CFURL, mediaBox: &box, info))
        for page in pages {
            context.beginPDFPage(nil)
            let text = NSAttributedString(string: page, attributes: [.font: NSFont.systemFont(ofSize: 14)])
            let setter = CTFramesetterCreateWithAttributedString(text)
            let path = CGPath(rect: box.insetBy(dx: 20, dy: 20), transform: nil)
            CTFrameDraw(CTFramesetterCreateFrame(setter, CFRange(), path, nil), context)
            context.endPDFPage()
        }
        context.closePDF()
        return url
    }

    @Test func convertsSelectedPagesWithoutRunningHeaders() async throws {
        let url = try makePDF((1...4).map { "Raport\nTresc \("abcd".prefix($0))\n\($0)" })
        defer { try? FileManager.default.removeItem(at: url) }
        let result = try await engine.convert(url, options: ConversionOptions(pages: .indices([1, 2])))
        #expect(result.pages == [.init(index: 1, markdown: "Tresc ab"), .init(index: 2, markdown: "Tresc abc")])
        #expect(result.markdown == "Tresc ab\n\nTresc abc")
    }

    @Test func requiresCorrectPassword() async throws {
        let url = try makePDF(["Tajne"], password: "abc")
        defer { try? FileManager.default.removeItem(at: url) }
        await #expect(throws: ConversionError.documentIsLocked) {
            try await engine.convert(url, options: ConversionOptions())
        }
        await #expect(throws: ConversionError.wrongPassword) {
            try await engine.convert(url, options: ConversionOptions(), password: "x", onProgress: { _, _ in })
        }
        let result = try await engine.convert(url, options: ConversionOptions(), password: "abc", onProgress: { _, _ in })
        #expect(result.markdown == "Tajne")
    }
}
