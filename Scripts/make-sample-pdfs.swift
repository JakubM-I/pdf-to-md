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
