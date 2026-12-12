import Foundation
import PDFKit

extension PDFDocument {
    static func open(_ url: URL, password: String?) throws(ConversionError) -> PDFDocument {
        guard let document = PDFDocument(url: url) else { throw .cannotOpenDocument(url) }
        if document.isLocked {
            guard let password else { throw .documentIsLocked }
            guard document.unlock(withPassword: password) else { throw .wrongPassword }
        }
        return document
    }
}
