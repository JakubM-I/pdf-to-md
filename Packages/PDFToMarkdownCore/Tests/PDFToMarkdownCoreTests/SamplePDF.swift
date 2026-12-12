import AppKit
import PDFKit
import Testing

/// Rysuje strony PDF do testów: cyfrowe albo jako obraz (skan), opcjonalnie obrócone.
struct SamplePDF {
    static let size = CGSize(width: 595, height: 842)

    static func make(scan: Bool = false, rotation: Int = 0, pages: [(SamplePDF) -> Void]) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).pdf")
        var box = CGRect(origin: .zero, size: size)
        let pdf = try #require(CGContext(url as CFURL, mediaBox: &box, nil))
        for draw in pages {
            pdf.beginPDFPage(nil)
            if scan {
                let bitmap = try #require(CGContext(
                    data: nil, width: 1190, height: 1684, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
                ))
                bitmap.setFillColor(CGColor(red: 0.97, green: 0.96, blue: 0.92, alpha: 1))
                bitmap.fill(CGRect(x: 0, y: 0, width: 1190, height: 1684))
                bitmap.scaleBy(x: 2, y: 2)
                draw(SamplePDF(context: bitmap))
                pdf.draw(try #require(bitmap.makeImage()), in: box)
            } else {
                draw(SamplePDF(context: pdf))
            }
            pdf.endPDFPage()
        }
        pdf.closePDF()
        if rotation != 0 {
            let document = try #require(PDFDocument(url: url))
            for index in 0..<document.pageCount { document.page(at: index)?.rotation = rotation }
            document.write(to: url)
        }
        return url
    }

    let context: CGContext

    /// `top` liczony od góry strony.
    func text(_ text: String, size: CGFloat = 11, bold: Bool = false, x: CGFloat = 60, top: CGFloat, width: CGFloat = 475) {
        let font = NSFont(name: bold ? "Helvetica-Bold" : "Helvetica", size: size)!
        let style = NSMutableParagraphStyle()
        style.paragraphSpacing = 8
        let string = NSAttributedString(string: text, attributes: [.font: font, .paragraphStyle: style])
        let rect = CGRect(x: x, y: Self.size.height - top - 400, width: width, height: 400)
        let frame = CTFramesetterCreateFrame(
            CTFramesetterCreateWithAttributedString(string), CFRange(), CGPath(rect: rect, transform: nil), nil
        )
        CTFrameDraw(frame, context)
    }

    /// Obraz z wyraźnym wzorem: czerwony po lewej, niebieski po prawej.
    func image(_ rect: CGRect, opaque: Bool = true) {
        let bitmap = CGContext(
            data: nil, width: 400, height: 200, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        bitmap.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        bitmap.fill(CGRect(x: 0, y: 0, width: 200, height: 200))
        bitmap.setFillColor(CGColor(red: 0, green: 0, blue: 1, alpha: 1))
        bitmap.fill(CGRect(x: 200, y: 0, width: 200, height: 200))
        context.draw(bitmap.makeImage()!, in: CGRect(x: rect.minX, y: Self.size.height - rect.maxY, width: rect.width, height: rect.height))
    }

    func table(_ rows: [[String]], top: CGFloat, columnWidth: CGFloat = 150) {
        for (row, cells) in rows.enumerated() {
            for (column, cell) in cells.enumerated() {
                let rect = CGRect(
                    x: 60 + CGFloat(column) * columnWidth, y: Self.size.height - top - CGFloat(row + 1) * 24,
                    width: columnWidth, height: 24
                )
                context.stroke(rect)
                text(cell, bold: row == 0, x: rect.minX + 6, top: top + CGFloat(row) * 24 + 5, width: columnWidth - 12)
            }
        }
    }
}
