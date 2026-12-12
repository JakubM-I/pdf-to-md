import Foundation
import PDFKit

/// Układ strony (akapity, listy, tabele, kolumny) rozpoznaje Vision. Tekst pochodzi z warstwy
/// tekstowej PDF, bo jest w niej bezbłędny, a ze skanów z OCR.
public struct VisionEngine: ConversionEngine {
    public init() {}

    /// Pierwsze użycie modelu po instalacji trwa nawet ponad minutę, więc rozgrzewamy go wcześniej.
    public func prepare() async {
        guard let context = CGContext(
            data: nil, width: 200, height: 200, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ), let image = context.makeImage() else { return }
        _ = try? await VisionLayout.recognize(image, size: CGSize(width: 200, height: 200))
    }

    public func convert(
        _ fileURL: URL,
        options: ConversionOptions,
        password: String?,
        onProgress: @Sendable (_ completed: Int, _ total: Int) -> Void
    ) async throws -> ConversionResult {
        let document = try PDFDocument.open(fileURL, password: password)
        let indices = options.pages.resolved(pageCount: document.pageCount)
        var lines: [Int: [TextLine]] = [:]
        var regions: [Int: [LayoutRegion]] = [:]

        for (position, index) in indices.enumerated() {
            try Task.checkCancellation()
            guard let page = document.page(at: index) else { continue }
            let digital = options.ocr == .always ? [] : PDFTextReader.lines(of: page)
            do {
                let layout = try await VisionLayout.recognize(page)
                regions[index] = layout?.regions ?? []
                if usesOCR(digital: digital, recognized: layout?.lines ?? [], mode: options.ocr) {
                    lines[index] = layout?.lines ?? []
                } else {
                    lines[index] = digital.flatMap { PDFTextReader.split($0, at: layout?.paragraphs ?? [], on: page) }
                }
            } catch {
                // Bez analizy układu nadal mamy tekst. Skan bez niej byłby pusty, więc zgłaszamy błąd.
                guard !digital.isEmpty || options.ocr == .never, !Task.isCancelled else { throw error }
                lines[index] = digital
            }
            onProgress(position + 1, indices.count)
        }

        if options.removeHeadersAndFooters {
            // Paginę widać dopiero na tle całego dokumentu. Spoza zakresu czytamy tylko warstwę tekstową.
            var context = lines
            for index in 0..<document.pageCount where context[index] == nil && options.ocr != .always {
                context[index] = document.page(at: index).map(PDFTextReader.lines) ?? []
            }
            for (index, kept) in RunningHeaders.remove(from: context) where lines[index] != nil {
                lines[index] = kept
            }
        }

        let images = try options.images == .save ? extractImages(from: document, pages: indices, options: options) : [:]
        let blocks = indices.map { index in
            PageLayout.blocks(
                lines: lines[index] ?? [], regions: regions[index] ?? [],
                images: (images[index] ?? []).enumerated().map { number, image in
                    (box: image.box, link: "![Obraz \(number + 1)](\(image.file.path))")
                }
            )
        }
        let writer = MarkdownWriter(pages: blocks, options: options)
        return ConversionResult(pages: zip(indices, blocks).map { index, blocks in
            ConvertedPage(index: index, markdown: writer.markdown(for: blocks), images: (images[index] ?? []).map(\.file))
        })
    }

    private func extractImages(
        from document: PDFDocument, pages indices: [Int], options: ConversionOptions
    ) throws -> [Int: [(box: CGRect, file: ExtractedImage)]] {
        // Logo powtarzane na stronach widać dopiero na tle całego dokumentu.
        let context = options.removeHeadersAndFooters ? Array(0..<document.pageCount) : indices
        var placements: [Int: [ImagePlacement]] = [:]
        for index in context {
            try Task.checkCancellation()
            placements[index] = document.page(at: index).map(PDFImageReader.placements) ?? []
        }
        if options.removeHeadersAndFooters { placements = PDFImageReader.removeRepeated(from: placements) }

        var images: [Int: [(box: CGRect, file: ExtractedImage)]] = [:]
        for index in indices {
            try Task.checkCancellation()
            guard let page = document.page(at: index) else { continue }
            for image in PDFImageReader.readingOrder(placements[index] ?? []) {
                guard let data = PDFImageReader.data(of: image, on: page) else { continue }
                let number = (images[index]?.count ?? 0) + 1
                let name = "strona-\(index + 1)-obraz-\(number).\(image.isPhoto ? "jpg" : "png")"
                images[index, default: []].append((image.box, ExtractedImage(name: name, data: data)))
            }
        }
        return images
    }

    private func usesOCR(digital: [TextLine], recognized: [TextLine], mode: ConversionOptions.OCRMode) -> Bool {
        switch mode {
        case .always: true
        case .never: false
        case .automatic:
            // Skan miewa dopisaną cyfrowo stopkę albo pieczątkę, więc sama obecność tekstu nie wystarcza.
            count(digital) * 10 < count(recognized) * 3
        }
    }

    private func count(_ lines: [TextLine]) -> Int {
        lines.reduce(0) { $0 + $1.text.count(where: { !$0.isWhitespace }) }
    }
}
