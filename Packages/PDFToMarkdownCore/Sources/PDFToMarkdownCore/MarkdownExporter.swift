import Foundation

/// Zapisuje gotowe dokumenty Markdown do wybranego folderu.
public struct MarkdownExporter: Sendable {
    public enum ConflictPolicy: Sendable, CaseIterable {
        case keepBoth, replace, skip
    }

    public struct Document: Sendable {
        public var name: String
        public var markdown: String
        public var images: [ExtractedImage]

        /// - Parameter name: nazwa pliku bez rozszerzenia.
        public init(name: String, markdown: String, images: [ExtractedImage] = []) {
            self.name = name
            self.markdown = markdown
            self.images = images
        }
    }

    public init() {}

    /// Obrazy trafiają do `_assets/<nazwa pliku>/`, żeby dokumenty w jednym folderze się nie mieszały.
    /// Zwraca adresy zapisanych plików Markdown. Pominięte pliki nie trafiają na listę.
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
            } else if policy != .replace, !document.images.isEmpty,
                      FileManager.default.fileExists(atPath: imageFolder(for: url).path) {
                // Obrazy po innym dokumencie o tej samej nazwie.
                url = freeURL(for: document.name, in: folder)
            }
            let markdown = try exportImages(of: document, for: url)
            try Data((markdown + "\n").utf8).write(to: url, options: .atomic)
            written.append(url)
        }
        return written
    }

    private func imageFolder(for url: URL) -> URL {
        url.deletingLastPathComponent().appending(path: ExtractedImage.folder)
            .appending(path: url.deletingPathExtension().lastPathComponent)
    }

    /// Zapisuje obrazy, do których tekst nadal się odwołuje, i zwraca tekst z docelowymi ścieżkami.
    private func exportImages(of document: Document, for url: URL) throws -> String {
        let used = document.images.filter { document.markdown.contains($0.path) }
        guard !used.isEmpty else { return document.markdown }
        let folder = imageFolder(for: url)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Spacje i nawiasy w nazwie zepsułyby odnośnik.
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        let name = folder.lastPathComponent
        let encodedName = name.addingPercentEncoding(withAllowedCharacters: allowed) ?? name
        var markdown = document.markdown
        for image in used {
            try image.data.write(to: folder.appending(path: image.name), options: .atomic)
            markdown = markdown.replacing(image.path, with: "\(ExtractedImage.folder)/\(encodedName)/\(image.name)")
        }
        return markdown
    }

    private func freeURL(for name: String, in folder: URL) -> URL {
        var number = 2
        while true {
            let url = folder.appending(path: "\(name) \(number).md")
            if !FileManager.default.fileExists(atPath: url.path),
               !FileManager.default.fileExists(atPath: imageFolder(for: url).path) { return url }
            number += 1
        }
    }
}
