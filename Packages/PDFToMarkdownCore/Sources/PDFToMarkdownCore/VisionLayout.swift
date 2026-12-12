import AppKit
import PDFKit
import Vision

/// Układ strony i tekst odczytane z jej obrazu.
struct VisionLayout {
    var regions: [LayoutRegion]
    var lines: [TextLine]
    /// Położenie akapitów, także tych wewnątrz list i tabel.
    var paragraphs: [CGRect]

    static func recognize(_ page: PDFPage) async throws -> VisionLayout? {
        let size = PDFTextReader.size(of: page)
        guard let image = render(page, size: size) else { return nil }
        return try await recognize(image, size: size)
    }

    static func recognize(_ image: CGImage, size: CGSize) async throws -> VisionLayout? {
        var request = RecognizeDocumentsRequest()
        request.textRecognitionOptions.automaticallyDetectLanguage = true
        return try await request.perform(on: image).first.map { VisionLayout($0.document, size: size) }
    }

    private init(_ document: DocumentObservation.Container, size: CGSize) {
        func rect(_ region: NormalizedRegion) -> CGRect { region.boundingBox.toImageCoordinates(size, origin: .lowerLeft) }

        paragraphs = document.paragraphs.map { rect($0.boundingRegion) }
        lines = document.paragraphs.flatMap(\.lines).map {
            let box = $0.boundingBox.toImageCoordinates(size, origin: .lowerLeft)
            return TextLine(text: $0.transcript, box: box, fontSize: Self.fontSize(of: $0.transcript, in: box), isEstimated: true)
        }

        // Akapity podają kolejność czytania. Lista i tabela wchodzą w miejsce swojego pierwszego akapitu.
        var structures: [LayoutRegion] = document.tables.map { table in
            .table(rect(table.boundingRegion), rows: table.rows.map { $0.map { rect($0.content.boundingRegion) } })
        }
        structures += document.lists.map { list in
            .list(rect(list.boundingRegion), items: list.items.map { rect($0.content.boundingRegion) })
        }.filter { list in !structures.contains { $0.box.contains(list.box.center) } }

        regions = []
        for paragraph in paragraphs {
            if let structure = structures.first(where: { $0.box.insetBy(dx: -2, dy: -2).contains(paragraph.center) }) {
                if !regions.contains(structure) { regions.append(structure) }
            } else {
                regions.append(.paragraph(paragraph))
            }
        }
    }

    /// Wysokość ramki zależy od liter w linii ("sów" i "pąk"), szerokość jest stabilniejsza.
    private static func fontSize(of text: String, in box: CGRect) -> CGFloat {
        let width = NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 10)]).size().width
        return width > 0 ? box.width / width * 10 : box.height
    }

    private static func render(_ page: PDFPage, size: CGSize) -> CGImage? {
        // 216 dpi wystarcza do drobnego druku. Duże arkusze ograniczamy do 5000 pikseli.
        let scale = min(3, 5000 / max(size.width, size.height, 1))
        guard let context = CGContext(
            data: nil, width: Int(size.width * scale), height: Int(size.height * scale),
            bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }
        context.setFillColor(.white)
        context.fill(CGRect(x: 0, y: 0, width: context.width, height: context.height))
        context.scaleBy(x: scale, y: scale)
        page.draw(with: PDFTextReader.box, to: context)
        return context.makeImage()
    }
}

extension CGRect {
    var center: CGPoint { CGPoint(x: midX, y: midY) }
}
