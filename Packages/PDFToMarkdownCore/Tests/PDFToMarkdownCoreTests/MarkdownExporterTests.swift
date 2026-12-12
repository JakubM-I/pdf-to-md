import Foundation
import Testing
@testable import PDFToMarkdownCore

@Suite struct MarkdownExporterTests {
    private let exporter = MarkdownExporter()

    private func withFolder(_ body: (URL) throws -> Void) throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data("stary".utf8).write(to: folder.appending(path: "a.md"))
        try body(folder)
    }

    private func text(_ name: String, in folder: URL) throws -> String {
        try String(contentsOf: folder.appending(path: name), encoding: .utf8)
    }

    @Test func keepBothAddsNumber() throws {
        try withFolder { folder in
            let urls = try exporter.export([.init(name: "a", markdown: "nowy")], to: folder, onConflict: .keepBoth)
            #expect(urls.map(\.lastPathComponent) == ["a 2.md"])
            #expect(try text("a.md", in: folder) == "stary")
        }
    }

    @Test func replaceOverwritesAndSkipLeavesFile() throws {
        try withFolder { folder in
            #expect(try exporter.export([.init(name: "a", markdown: "x")], to: folder, onConflict: .skip).isEmpty)
            #expect(try text("a.md", in: folder) == "stary")
            _ = try exporter.export([.init(name: "a", markdown: "nowy")], to: folder, onConflict: .replace)
            #expect(try text("a.md", in: folder) == "nowy\n")
        }
    }

    @Test(arguments: MarkdownExporter.ConflictPolicy.allCases)
    func neverLosesDocumentsFromSameExport(_ policy: MarkdownExporter.ConflictPolicy) throws {
        try withFolder { folder in
            let documents = [MarkdownExporter.Document(name: "b", markdown: "1"), .init(name: "b", markdown: "2")]
            let urls = try exporter.export(documents, to: folder, onConflict: policy)
            #expect(urls.map(\.lastPathComponent) == ["b.md", "b 2.md"])
        }
    }
}
