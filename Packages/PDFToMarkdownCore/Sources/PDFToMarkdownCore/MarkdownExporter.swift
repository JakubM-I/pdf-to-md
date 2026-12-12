import Foundation

/// Zapisuje gotowe dokumenty Markdown do wybranego folderu.
public struct MarkdownExporter: Sendable {
    public enum ConflictPolicy: Sendable, CaseIterable {
        case keepBoth, replace, skip
    }

    public struct Document: Sendable {
        public var name: String
        public var markdown: String

        /// - Parameter name: nazwa pliku bez rozszerzenia.
        public init(name: String, markdown: String) {
            self.name = name
            self.markdown = markdown
        }
    }

    public init() {}

    /// Zwraca adresy zapisanych plików. Pominięte pliki nie trafiają na listę.
    public func export(_ documents: [Document], to folder: URL, onConflict policy: ConflictPolicy) throws -> [URL] {
        var written: [URL] = []
        for document in documents {
            var url = folder.appending(path: "\(document.name).md")
            // Plik z tego samego eksportu nigdy nie jest zastępowany ani pomijany.
            let isOwnFile = written.contains { $0.path.lowercased() == url.path.lowercased() }
            if FileManager.default.fileExists(atPath: url.path) {
                switch policy {
                case .skip where !isOwnFile: continue
                case .replace where !isOwnFile: break
                default: url = freeURL(for: document.name, in: folder)
                }
            }
            try Data((document.markdown + "\n").utf8).write(to: url, options: .atomic)
            written.append(url)
        }
        return written
    }

    private func freeURL(for name: String, in folder: URL) -> URL {
        var number = 2
        while true {
            let url = folder.appending(path: "\(name) \(number).md")
            if !FileManager.default.fileExists(atPath: url.path) { return url }
            number += 1
        }
    }
}
