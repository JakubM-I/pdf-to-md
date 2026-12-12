import CoreGraphics
import ImageIO
import PDFKit
import UniformTypeIdentifiers

/// Miejsce obrazu na wyświetlanej stronie.
struct ImagePlacement: Equatable {
    var box: CGRect
    /// Piksele oryginału na punkt strony.
    var scale: CGFloat
    /// Oryginał skompresowany stratnie, czyli zwykle zdjęcie.
    var isPhoto: Bool
}

/// Znajduje obrazy osadzone na stronie i wycina je z narysowanej strony. Dzięki temu
/// przezroczystość, kadrowanie i rzadkie formaty wyglądają tak samo jak w PDF.
/// Nie obejmuje rysunków wektorowych.
enum PDFImageReader {
    /// Mniejsze obrazy to zwykle ikony i ozdobniki.
    private static let minimumSide: CGFloat = 24

    static func placements(on page: PDFPage) -> [ImagePlacement] {
        guard let content = page.pageRef else { return [] }
        let size = PDFTextReader.size(of: page)
        let toView = page.transform(for: PDFTextReader.box)
        let found = ContentScanner.images(on: content).compactMap { image -> ImagePlacement? in
            let box = image.box.applying(toView).intersection(CGRect(origin: .zero, size: size))
            guard !box.isNull, !box.isEmpty else { return nil }
            return ImagePlacement(box: box, scale: image.scale, isPhoto: image.isPhoto)
        }
        // Obraz na całej stronie to skan albo tło. Skan bywa też pocięty na paski, więc sprawdzamy dwa razy.
        let isPicture = { (image: ImagePlacement) in image.box.width * image.box.height < size.width * size.height * 0.8 }
        return merged(found.filter(isPicture)).filter {
            isPicture($0) && min($0.box.width, $0.box.height) >= minimumSide
        }
    }

    /// Odrzuca obrazy z tego samego miejsca na większości stron, np. logo w nagłówku.
    static func removeRepeated(from pages: [Int: [ImagePlacement]]) -> [Int: [ImagePlacement]] {
        func isSamePlace(_ first: CGRect, _ second: CGRect) -> Bool {
            abs(first.minX - second.minX) < 3 && abs(first.minY - second.minY) < 3
                && abs(first.width - second.width) < 3 && abs(first.height - second.height) < 3
        }
        return pages.mapValues { images in
            images.filter { image in
                let repeats = pages.values.count { $0.contains { isSamePlace($0.box, image.box) } }
                return repeats < 3 || repeats * 2 <= pages.count
            }
        }
    }

    /// Od góry strony, a obrazy obok siebie od lewej, nawet jeśli nie są równo ustawione.
    static func readingOrder(_ images: [ImagePlacement]) -> [ImagePlacement] {
        var rows: [[ImagePlacement]] = []
        for image in images.sorted(by: { $0.box.midY > $1.box.midY }) {
            if let first = rows.last?.first, first.box.minY < image.box.midY {
                rows[rows.count - 1].append(image)
            } else {
                rows.append([image])
            }
        }
        return rows.flatMap { $0.sorted { $0.box.minX < $1.box.minX } }
    }

    static func data(of image: ImagePlacement, on page: PDFPage) -> Data? {
        let scale = min(max(image.scale, 2), 5000 / max(image.box.width, image.box.height))
        guard let context = CGContext(
            data: nil, width: max(Int(image.box.width * scale), 1), height: max(Int(image.box.height * scale), 1),
            bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }
        context.setFillColor(.white)
        context.fill(CGRect(x: 0, y: 0, width: context.width, height: context.height))
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -image.box.minX, y: -image.box.minY)
        page.draw(with: PDFTextReader.box, to: context)

        let data = NSMutableData()
        let type = image.isPhoto ? UTType.jpeg : .png
        guard let picture = context.makeImage(),
              let destination = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, picture, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }

    /// Programy dzielą czasem jeden obraz na stykające się kafelki.
    private static func merged(_ images: [ImagePlacement]) -> [ImagePlacement] {
        var result: [ImagePlacement] = []
        for image in images {
            var image = image
            while let index = result.firstIndex(where: { $0.box.insetBy(dx: -1, dy: -1).intersects(image.box) }) {
                let other = result.remove(at: index)
                image = ImagePlacement(
                    box: image.box.union(other.box), scale: max(image.scale, other.scale), isPhoto: image.isPhoto && other.isPhoto
                )
            }
            result.append(image)
        }
        return result
    }
}

/// Przechodzi przez polecenia rysowania strony i śledzi układ współrzędnych oraz prostokątne kadrowanie.
private final class ContentScanner {
    private struct State {
        var transform = CGAffineTransform.identity
        var clip = CGRect.infinite
    }

    private var state = State()
    private var saved: [State] = []
    /// Bieżąca ścieżka, jeśli jest jednym prostokątem.
    private var path: CGRect?
    private var isPathComplex = false
    private var clipsToPath = false
    private var depth = 0
    private var images: [ImagePlacement] = []

    static func images(on page: CGPDFPage) -> [ImagePlacement] {
        let scanner = ContentScanner()
        let stream = CGPDFContentStreamCreateWithPage(page)
        scanner.scan(stream)
        CGPDFContentStreamRelease(stream)
        return scanner.images
    }

    private func scan(_ stream: CGPDFContentStreamRef) {
        guard let table = Self.makeOperators() else { return }
        let scanner = CGPDFScannerCreate(stream, table, Unmanaged.passUnretained(self).toOpaque())
        CGPDFScannerScan(scanner)
        CGPDFScannerRelease(scanner)
        CGPDFOperatorTableRelease(table)
    }

    private static func of(_ info: UnsafeMutableRawPointer?) -> ContentScanner {
        Unmanaged<ContentScanner>.fromOpaque(info!).takeUnretainedValue()
    }

    private static func makeOperators() -> CGPDFOperatorTableRef? {
        guard let table = CGPDFOperatorTableCreate() else { return nil }
        CGPDFOperatorTableSetCallback(table, "q") { _, info in
            let this = ContentScanner.of(info)
            this.saved.append(this.state)
        }
        CGPDFOperatorTableSetCallback(table, "Q") { _, info in
            let this = ContentScanner.of(info)
            if let state = this.saved.popLast() { this.state = state }
        }
        CGPDFOperatorTableSetCallback(table, "cm") { scanner, info in
            let this = ContentScanner.of(info)
            guard let n = ContentScanner.numbers(6, from: scanner) else { return }
            this.state.transform = CGAffineTransform(a: n[0], b: n[1], c: n[2], d: n[3], tx: n[4], ty: n[5])
                .concatenating(this.state.transform)
        }
        CGPDFOperatorTableSetCallback(table, "re") { scanner, info in
            let this = ContentScanner.of(info)
            guard let n = ContentScanner.numbers(4, from: scanner) else { return }
            if this.path != nil { this.isPathComplex = true }
            this.path = CGRect(x: n[0], y: n[1], width: n[2], height: n[3]).applying(this.state.transform)
        }
        for name in ["m", "l", "c", "v", "y"] {
            CGPDFOperatorTableSetCallback(table, name) { _, info in ContentScanner.of(info).isPathComplex = true }
        }
        for name in ["W", "W*"] {
            CGPDFOperatorTableSetCallback(table, name) { _, info in ContentScanner.of(info).clipsToPath = true }
        }
        for name in ["n", "f", "F", "f*", "S", "s", "B", "B*", "b", "b*"] {
            CGPDFOperatorTableSetCallback(table, name) { _, info in ContentScanner.of(info).endPath() }
        }
        CGPDFOperatorTableSetCallback(table, "Do") { scanner, info in
            var name: UnsafePointer<CChar>?
            guard CGPDFScannerPopName(scanner, &name), let name else { return }
            ContentScanner.of(info).draw(name, in: CGPDFScannerGetContentStream(scanner))
        }
        return table
    }

    private static func numbers(_ count: Int, from scanner: CGPDFScannerRef) -> [CGFloat]? {
        var values: [CGFloat] = []
        for _ in 0..<count {
            var value: CGPDFReal = 0
            guard CGPDFScannerPopNumber(scanner, &value) else { return nil }
            values.append(value)
        }
        return values.reversed()
    }

    private func endPath() {
        // Kadr o innym kształcie pomijamy. Obraz wyjdzie wtedy z większym marginesem.
        if clipsToPath, !isPathComplex, let path { state.clip = state.clip.intersection(path) }
        path = nil
        isPathComplex = false
        clipsToPath = false
    }

    private func draw(_ name: UnsafePointer<CChar>, in content: CGPDFContentStreamRef) {
        var stream: CGPDFStreamRef?
        guard let object = CGPDFContentStreamGetResource(content, "XObject", name),
              CGPDFObjectGetValue(object, .stream, &stream), let stream,
              let dictionary = CGPDFStreamGetDictionary(stream) else { return }
        var subtype: UnsafePointer<CChar>?
        guard CGPDFDictionaryGetName(dictionary, "Subtype", &subtype), let subtype else { return }
        switch String(cString: subtype) {
        case "Image": addImage(dictionary)
        case "Form": drawForm(stream, dictionary, parent: content)
        default: break
        }
    }

    private func addImage(_ dictionary: CGPDFDictionaryRef) {
        // Obraz zawsze wypełnia kwadrat jednostkowy w bieżącym układzie współrzędnych.
        let box = CGRect(x: 0, y: 0, width: 1, height: 1).applying(state.transform).intersection(state.clip)
        guard !box.isNull, !box.isEmpty else { return }
        var width: CGPDFInteger = 0
        CGPDFDictionaryGetInteger(dictionary, "Width", &width)
        let drawnWidth = hypot(state.transform.a, state.transform.b)
        images.append(ImagePlacement(box: box, scale: CGFloat(width) / max(drawnWidth, 1), isPhoto: Self.isPhoto(dictionary)))
    }

    private static func isPhoto(_ dictionary: CGPDFDictionaryRef) -> Bool {
        var mask: CGPDFStreamRef?
        // Z maską to raczej logo albo rysunek na przezroczystym tle.
        if CGPDFDictionaryGetStream(dictionary, "SMask", &mask) { return false }
        var name: UnsafePointer<CChar>?
        if !CGPDFDictionaryGetName(dictionary, "Filter", &name) {
            var filters: CGPDFArrayRef?
            guard CGPDFDictionaryGetArray(dictionary, "Filter", &filters), let filters, CGPDFArrayGetCount(filters) > 0 else { return false }
            CGPDFArrayGetName(filters, CGPDFArrayGetCount(filters) - 1, &name)
        }
        return name.map { ["DCTDecode", "JPXDecode"].contains(String(cString: $0)) } ?? false
    }

    private func drawForm(_ stream: CGPDFStreamRef, _ dictionary: CGPDFDictionaryRef, parent: CGPDFContentStreamRef) {
        // Uszkodzony plik może odwoływać się do samego siebie.
        guard depth < 8 else { return }
        let outer = (state, saved)
        var matrix: CGPDFArrayRef?
        if CGPDFDictionaryGetArray(dictionary, "Matrix", &matrix), let matrix, let n = Self.numbers(6, in: matrix) {
            state.transform = CGAffineTransform(a: n[0], b: n[1], c: n[2], d: n[3], tx: n[4], ty: n[5]).concatenating(state.transform)
        }
        var bounds: CGPDFArrayRef?
        if CGPDFDictionaryGetArray(dictionary, "BBox", &bounds), let bounds, let n = Self.numbers(4, in: bounds) {
            let box = CGRect(x: min(n[0], n[2]), y: min(n[1], n[3]), width: abs(n[2] - n[0]), height: abs(n[3] - n[1]))
            state.clip = state.clip.intersection(box.applying(state.transform))
        }
        var resources: CGPDFDictionaryRef?
        CGPDFDictionaryGetDictionary(dictionary, "Resources", &resources)
        let content = CGPDFContentStreamCreateWithStream(stream, resources ?? dictionary, parent)
        saved = []
        depth += 1
        scan(content)
        depth -= 1
        CGPDFContentStreamRelease(content)
        (state, saved) = outer
    }

    private static func numbers(_ count: Int, in array: CGPDFArrayRef) -> [CGFloat]? {
        let values = (0..<count).compactMap { index -> CGFloat? in
            var value: CGPDFReal = 0
            return CGPDFArrayGetNumber(array, index, &value) ? value : nil
        }
        return values.count == count ? values : nil
    }
}
