// Tworzy pliki PDF do testów interfejsu: zwykłe, z hasłem i skan bez warstwy tekstowej.
// Użycie: swift Scripts/make-sample-pdfs.swift <folder>
import AppKit

let dir = CommandLine.arguments[1]
func make(_ name: String, _ pages: [String], password: String? = nil, scan: Bool = false) {
    var box = CGRect(x: 0, y: 0, width: 595, height: 842)
    let info = password.map { [kCGPDFContextUserPassword: $0, kCGPDFContextOwnerPassword: $0] as CFDictionary }
    let pdf = CGContext(URL(fileURLWithPath: "\(dir)/\(name)") as CFURL, mediaBox: &box, info)!
    for p in pages {
        pdf.beginPDFPage(nil)
        let target = scan ? CGContext(data: nil, width: 595, height: 842, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)! : pdf
        if scan { target.setFillColor(CGColor(red: 0.95, green: 0.93, blue: 0.87, alpha: 1)); target.fill(box) }
        let s = NSAttributedString(string: p, attributes: [.font: NSFont(name: "Georgia", size: 14)!])
        let f = CTFramesetterCreateFrame(CTFramesetterCreateWithAttributedString(s), CFRange(), CGPath(rect: box.insetBy(dx: 70, dy: 70), transform: nil), nil)
        CTFrameDraw(f, target)
        if scan { pdf.draw(target.makeImage()!, in: box) }
        pdf.endPDFPage()
    }
    pdf.closePDF()
}
let para = "Raport podsumowuje pomiary z trzech jezior, prowadzone od kwietnia do września. Próbki pobie-\nrano co dwa tygodnie, zawsze o tej samej porze dnia. Wyniki odbiegające od mediany sprawdzano ponownie."
make("raport-jakosc-wody.pdf", (1...8).map { n in "Raport sezonowy\n\nRozdział: \(["Wstęp","Metoda","Zakres","Wyniki","Tabele","Zmiany","Wnioski","Dodatek"][n-1])\n\n" + (0...(n % 4)).map { para + " Seria pomiarów numer \(n * 10 + $0 * 3)." }.joined(separator: "\n\n") + "\n\nStrona \(n) z 8" })
make("umowa-najmu.pdf", ["Umowa najmu lokalu\n\n" + para, "Obowiązki Najemcy\n\n" + para])
make("zestawienie-kosztow.pdf", ["Zestawienie kosztów\n\n" + para], password: "test123")
make("protokol-skan.pdf", ["Protokół zebrania\n\n" + para], scan: true)

// Dokument z pełną strukturą: nagłówki, listy, dwie kolumny, tabela i obraz.
func makeStructured(_ name: String) {
    var box = CGRect(x: 0, y: 0, width: 595, height: 842)
    let pdf = CGContext(URL(fileURLWithPath: "\(dir)/\(name)") as CFURL, mediaBox: &box, nil)!
    func text(_ text: String, size: CGFloat = 11, bold: Bool = false, x: CGFloat = 60, top: CGFloat, width: CGFloat = 475) {
        let style = NSMutableParagraphStyle()
        style.paragraphSpacing = 8
        let font = NSFont(name: bold ? "Helvetica-Bold" : "Helvetica", size: size)!
        let string = NSAttributedString(string: text, attributes: [.font: font, .paragraphStyle: style])
        let rect = CGRect(x: x, y: 442 - top, width: width, height: 400)
        CTFrameDraw(CTFramesetterCreateFrame(CTFramesetterCreateWithAttributedString(string), CFRange(), CGPath(rect: rect, transform: nil), nil), pdf)
    }
    let lake = "Pomiary prowadzono od kwietnia do września na trzech jeziorach, zawsze o tej samej porze dnia."
    pdf.beginPDFPage(nil)
    text("Raport o jakości wody", size: 24, bold: true, top: 60)
    text("Dokument podsumowuje cały sezon badań. " + lake, top: 110)
    text("Metoda badań", size: 16, bold: true, top: 170)
    text("•  pobranie próbek z trzech jezior,\n•  analizę laboratoryjną w ciągu doby,\n•  opracowanie wyników.", x: 75, top: 205)
    text("1.  Przygotowanie sprzętu\n2.  Pobór próbek\n3.  Transport do laboratorium", x: 75, top: 300)
    text("Lewa kolumna. " + lake + " " + lake, top: 400, width: 225)
    text("Prawa kolumna. " + lake + " " + lake, x: 310, top: 400, width: 225)
    for (row, cells) in [["Jezioro", "Odczyn", "Temperatura"], ["Duże", "7,2", "18,4"], ["Małe", "6,9", "19,1"]].enumerated() {
        for (column, cell) in cells.enumerated() {
            let rect = CGRect(x: 60 + column * 150, y: 238 - row * 24, width: 150, height: 24)
            pdf.stroke(rect)
            text(cell, bold: row == 0, x: rect.minX + 6, top: 585 + CGFloat(row) * 24, width: 138)
        }
    }
    let picture = CGContext(data: nil, width: 600, height: 240, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    for (index, height) in [90, 150, 210, 120, 180].enumerated() {
        picture.setFillColor(CGColor(red: 0.1, green: 0.4 + CGFloat(index) * 0.1, blue: 0.7, alpha: 1))
        picture.fill(CGRect(x: 20 + index * 116, y: 0, width: 96, height: height))
    }
    pdf.draw(picture.makeImage()!, in: CGRect(x: 60, y: 60, width: 200, height: 80))
    pdf.endPDFPage()
    pdf.closePDF()
}
makeStructured("struktura.pdf")
