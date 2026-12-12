import XCTest

/// Przechodzi przez główne ścieżki aplikacji. Pliki tworzy `make uitest`.
@MainActor
final class WorkspaceUITests: XCTestCase {
    private let samples = "/Users/Shared/pdf-to-md-uitests"
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-ApplePersistenceIgnoreState", "YES", "-showsRenderedMarkdown", "NO"]
        app.launch()
    }

    override func tearDown() async throws {
        attachScreenshot("koniec")
        app.terminate()
    }

    func testConvertsTextWithoutRunningHeaders() {
        attachScreenshot("stan pusty")
        addFile("raport-jakosc-wody.pdf")
        convert()
        let source = waitForSource()
        XCTAssertTrue(source.contains("Wstęp"), source)
        XCTAssertFalse(source.contains("Raport sezonowy"), source)
        XCTAssertFalse(source.contains("Strona 1 z 8"), source)
        let window = app.windows.firstMatch.frame
        XCTAssertTrue(window.contains(text(startingWith: "Gotowe 1 z 1").frame), "Kolejka wystaje poza okno")
        XCTAssertTrue(window.contains(app.radioButtons["Zakres"].frame), "Opcje wystają poza okno")
        app.radioButtons["Podgląd"].click()
        attachScreenshot("podgląd")
    }

    func testPageRange() {
        addFile("raport-jakosc-wody.pdf")
        convert()
        _ = waitForSource()
        app.radioButtons["Zakres"].click()
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.click()
        field.typeText("2-3, 9")
        XCTAssertTrue(text(startingWith: "Wpisz strony od 1 do 8").waitForExistence(timeout: 5))
        attachScreenshot("błędny zakres")
        field.typeKey("a", modifierFlags: .command)
        field.typeText("7")
        XCTAssertTrue(waitUntil { (self.sourceText ?? "").contains("Wnioski") })
        XCTAssertEqual(app.textViews.count, 1)
    }

    func testPassword() {
        addFile("zestawienie-kosztow.pdf")
        let field = app.secureTextFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.click()
        field.typeText("zle\r")
        XCTAssertTrue(text(startingWith: "To hasło nie pasuje").waitForExistence(timeout: 5))
        attachScreenshot("złe hasło")
        field.click()
        field.typeText("test123\r")
        convert()
        XCTAssertTrue(waitForSource().contains("Zestawienie"))
    }

    func testScanWithoutText() {
        addFile("protokol-skan.pdf")
        convert()
        XCTAssertTrue(text(startingWith: "Brak tekstu na wybranych").waitForExistence(timeout: 10))
        XCTAssertFalse(app.toolbars.buttons["Eksportuj"].isEnabled)
    }

    func testWarnsBeforeDiscardingEdits() {
        addFile("umowa-najmu.pdf")
        convert()
        _ = waitForSource()
        let editor = app.textViews.firstMatch
        editor.click()
        editor.typeText("POPRAWKA")
        let option = app.switches.element(boundBy: 2)
        option.click()
        let keep = app.buttons["Zachowaj poprawki"]
        XCTAssertTrue(keep.waitForExistence(timeout: 5))
        attachScreenshot("ostrzeżenie")
        keep.click()
        XCTAssertTrue(waitForSource().contains("POPRAWKA"))
        option.click()
        app.buttons["Konwertuj ponownie"].click()
        XCTAssertTrue(waitUntil { !(self.sourceText ?? "POPRAWKA").contains("POPRAWKA") })
    }

    func testScrollingMarkdownMovesPDF() {
        addFile("raport-jakosc-wody.pdf")
        convert()
        _ = waitForSource()
        let editor = app.textViews.firstMatch
        editor.hover()
        editor.scroll(byDeltaX: 0, deltaY: -1500)
        // Treść PDF nie jest dostępna dla testu, więc wynik oceniamy na zrzucie.
        Thread.sleep(forTimeInterval: 1)
        attachScreenshot("przewinięty Markdown")
    }

    func testExportsToChosenFolder() {
        addFile("raport-jakosc-wody.pdf")
        addFile("umowa-najmu.pdf")
        app.typeKey("r", modifierFlags: .command)
        XCTAssertTrue(text(startingWith: "Gotowe 2 z 2").waitForExistence(timeout: 15))
        app.typeKey("e", modifierFlags: .command)
        let choose = app.buttons["Wybierz…"]
        XCTAssertTrue(choose.waitForExistence(timeout: 5))
        choose.click()
        choosePath("\(samples)/eksport")
        let export = app.buttons["Eksportuj 2 pliki"]
        XCTAssertTrue(export.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntil { export.isEnabled })
        attachScreenshot("arkusz eksportu")
        export.click()
        XCTAssertTrue(text(startingWith: "Zapisano 2 pliki").waitForExistence(timeout: 10))
    }

    func testDraggingSplitHandleResizesPanes() {
        addFile("raport-jakosc-wody.pdf")
        convert()
        _ = waitForSource()
        let handle = app.descendants(matching: .any)["split-handle"].firstMatch
        XCTAssertTrue(handle.waitForExistence(timeout: 5))
        let before = handle.frame
        // Chwytamy przy samej krawędzi uchwytu, a nie na środku linii.
        let start = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.3))
        start.press(forDuration: 0.2, thenDragTo: start.withOffset(CGVector(dx: -60, dy: 0)))
        XCTAssertLessThan(handle.frame.midX, before.midX - 10)
        attachScreenshot("po zmianie podziału")
        let back = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.3))
        back.press(forDuration: 0.2, thenDragTo: back.withOffset(CGVector(dx: before.midX - handle.frame.midX, dy: 0)))
    }

    func testOpeningFromFinderKeepsWindow() async throws {
        addFile("raport-jakosc-wody.pdf")
        let running = try XCTUnwrap(NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first)
        let pid = running.processIdentifier
        let window = try XCTUnwrap(Self.mainWindows(of: pid).first)

        // Okno nie może zniknąć nawet na chwilę ani zostać zastąpione nowym.
        // Przerwa trwa ok. 40 ms, więc obserwujemy bez przerwy, zaczynając przed otwarciem plików.
        let observer = Task.detached {
            var seen: [[CGWindowID]] = []
            while !Task.isCancelled {
                let current = Self.mainWindows(of: pid)
                if current != seen.last { seen.append(current) }
                usleep(2000)
            }
            return seen
        }
        try await openFromFinder(["umowa-najmu.pdf", "protokol-skan.pdf"], with: XCTUnwrap(running.bundleURL))
        try await Task.sleep(for: .seconds(4))
        observer.cancel()
        let seen = await observer.value
        XCTAssertEqual(seen, [[window]], "Okna w kolejnych chwilach")
        XCTAssertTrue(text(startingWith: "umowa-najmu.pdf").exists)
        XCTAssertTrue(text(startingWith: "protokol-skan.pdf").exists)
    }

    func testOpeningFromFinderLaunchesApp() async throws {
        let bundle = try XCTUnwrap(NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first?.bundleURL)
        app.terminate()
        try await openFromFinder(["umowa-najmu.pdf"], with: bundle)
        XCTAssertTrue(text(startingWith: "umowa-najmu.pdf").waitForExistence(timeout: 15))
        XCTAssertEqual(app.windows.count, 1)
    }

    // MARK: Kroki

    private let bundleID = "com.jakubmusialowski.PDFToMarkdown"

    private func openFromFinder(_ names: [String], with application: URL) async throws {
        let urls = names.map { URL(filePath: "\(samples)/\($0)") }
        _ = try await NSWorkspace.shared.open(urls, withApplicationAt: application, configuration: .init())
    }

    /// Widoczne okna robocze aplikacji, bez pasków menu i drobnych okien systemowych.
    private nonisolated static func mainWindows(of pid: pid_t) -> [CGWindowID] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        return list.compactMap { info in
            guard info[kCGWindowOwnerPID as String] as? pid_t == pid,
                  info[kCGWindowLayer as String] as? Int == 0,
                  let bounds = info[kCGWindowBounds as String] as? [String: CGFloat],
                  bounds["Height", default: 0] > 400
            else { return nil }
            return info[kCGWindowNumber as String] as? CGWindowID
        }
    }

    private func addFile(_ name: String) {
        app.typeKey("o", modifierFlags: .command)
        choosePath("\(samples)/\(name)")
        XCTAssertTrue(text(startingWith: name).waitForExistence(timeout: 10), "Plik \(name) nie trafił do kolejki")
    }

    /// Wpisuje ścieżkę w systemowym oknie wyboru przez „Idź do folderu”.
    private func choosePath(_ path: String) {
        let panel = app.descendants(matching: .any)["open-panel"].firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: 10), "Okno wyboru się nie otworzyło")
        app.typeKey("g", modifierFlags: [.command, .shift])
        Thread.sleep(forTimeInterval: 1)
        app.typeText(path)
        Thread.sleep(forTimeInterval: 1)
        app.typeKey(.return, modifierFlags: [])
        Thread.sleep(forTimeInterval: 1)
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(panel.waitForNonExistence(timeout: 10), "Okno wyboru się nie zamknęło")
    }

    private func convert() {
        let button = app.buttons["Konwertuj"]
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        button.click()
    }

    private var sourceText: String? {
        let editor = app.textViews.firstMatch
        return editor.exists ? editor.value as? String : nil
    }

    private func waitForSource() -> String {
        XCTAssertTrue(app.textViews.firstMatch.waitForExistence(timeout: 15), "Brak wyniku konwersji")
        return sourceText ?? ""
    }

    /// SwiftUI podaje tekst raz jako etykietę, raz jako wartość elementu.
    private func text(startingWith prefix: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", prefix, prefix)).firstMatch
    }

    private func waitUntil(_ condition: () -> Bool) -> Bool {
        let deadline = Date(timeIntervalSinceNow: 10)
        while Date() < deadline {
            if condition() { return true }
            Thread.sleep(forTimeInterval: 0.3)
        }
        return condition()
    }

    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.windows.firstMatch.exists ? app.windows.firstMatch.screenshot() : XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
