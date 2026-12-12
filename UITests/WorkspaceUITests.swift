import XCTest

/// Przechodzi przez główne ścieżki aplikacji. Pliki tworzy `make uitest`.
@MainActor
final class WorkspaceUITests: XCTestCase {
    private let samples = "/Users/Shared/pdf-to-md-uitests"
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-ApplePersistenceIgnoreState", "YES"]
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
        showPreview()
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

    func testReadsScanUnlessOCRIsOff() throws {
        try skipWithoutVision()
        addFile("protokol-skan.pdf")
        convert()
        XCTAssertTrue(waitForSource().contains("zebrania"), sourceText ?? "")
        attachScreenshot("skan")
        choose("Nigdy", in: 0)
        XCTAssertTrue(text(startingWith: "Brak tekstu na wybranych").waitForExistence(timeout: 60))
        XCTAssertFalse(app.toolbars.buttons["Eksportuj"].isEnabled)
    }

    func testRecognizesStructure() throws {
        try skipWithoutVision()
        addFile("struktura.pdf")
        convert()
        let source = waitForSource()
        for part in ["# Raport o jakości wody", "## Metoda badań", "- pobranie próbek", "2. Pobór próbek", "| Duże | 7,2 |", "![Obraz 1](_assets/strona-1-obraz-1.png)"] {
            XCTAssertTrue(source.contains(part), "Brak „\(part)” w:\n\(source)")
        }
        attachScreenshot("struktura")
        showPreview()
        attachScreenshot("struktura, podgląd")
        let preview = app.radioButtons["Podgląd"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 12))
        preview.hover()
        preview.scroll(byDeltaX: 0, deltaY: -3000)
        Thread.sleep(forTimeInterval: 1)
        attachScreenshot("tabela, podgląd")
        choose("HTML", in: 1)
        XCTAssertTrue(waitForSource().contains("<tr><td>Duże</td><td>7,2</td>"), sourceText ?? "")
        choose("Pomiń", in: 2)
        XCTAssertTrue(waitUntil { !(self.sourceText ?? "_assets").contains("_assets") })
        showPreview()
        attachScreenshot("tabela HTML bez obrazu")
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
        addFile("struktura.pdf")
        app.typeKey("r", modifierFlags: .command)
        XCTAssertTrue(text(startingWith: "Gotowe 3 z 3").waitForExistence(timeout: 300))
        app.typeKey("e", modifierFlags: .command)
        let choose = app.buttons["Wybierz…"]
        XCTAssertTrue(choose.waitForExistence(timeout: 5))
        choose.click()
        choosePath("\(samples)/eksport")
        let export = app.buttons["Eksportuj 3 pliki"]
        XCTAssertTrue(export.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntil { export.isEnabled })
        attachScreenshot("arkusz eksportu")
        export.click()
        XCTAssertTrue(text(startingWith: "Zapisano 3 pliki").waitForExistence(timeout: 10))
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
        // `press` na macOS 27 nie wysyła zdarzeń myszy.
        start.click(forDuration: 0.2, thenDragTo: start.withOffset(CGVector(dx: -60, dy: 0)))
        XCTAssertLessThan(handle.frame.midX, before.midX - 10)
        attachScreenshot("po zmianie podziału")
        let back = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.3))
        back.click(forDuration: 0.2, thenDragTo: back.withOffset(CGVector(dx: before.midX - handle.frame.midX, dy: 0)))
    }

    /// Czy okno przy tym nie mignęło, sprawdza potem `Scripts/check-window-log.sh`.
    func testOpeningFromFinderWhileRunning() async throws {
        // Przerwany test asynchroniczny zawiesza cały przebieg.
        continueAfterFailure = true
        addFile("raport-jakosc-wody.pdf")
        let running = try XCTUnwrap(NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first)
        try await openFromFinder(["umowa-najmu.pdf", "struktura.pdf"], with: XCTUnwrap(running.bundleURL))
        XCTAssertTrue(text(startingWith: "umowa-najmu.pdf").waitForExistence(timeout: 10))
        XCTAssertTrue(text(startingWith: "struktura.pdf").waitForExistence(timeout: 10))
        XCTAssertEqual(app.windows.count, 1)
        // Konwersja potwierdza, że sandbox dał dostęp do pliku przekazanego przez Findera.
        app.typeKey("r", modifierFlags: .command)
        XCTAssertTrue(text(startingWith: "Gotowe 3 z 3").waitForExistence(timeout: 300))
    }

    func testOpeningFromFinderLaunchesApp() async throws {
        // Przerwany test asynchroniczny zawiesza cały przebieg.
        continueAfterFailure = true
        let bundle = try XCTUnwrap(NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first?.bundleURL)
        app.terminate()
        try await openFromFinder(["umowa-najmu.pdf"], with: bundle)
        XCTAssertTrue(text(startingWith: "umowa-najmu.pdf").waitForExistence(timeout: 15))
        XCTAssertEqual(app.windows.count, 1)
    }

    // MARK: Kroki

    /// Na maszynach GitHub z macOS 27 rozpoznawanie tekstu Vision zgłasza błąd, więc sprawdzamy je na macOS 26.
    private func skipWithoutVision() throws {
        var value: Int32 = 0, size = MemoryLayout<Int32>.size
        let isVirtual = sysctlbyname("kern.hv_vmm_present", &value, &size, nil, 0) == 0 && value == 1
        try XCTSkipIf(isVirtual && ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 27, "Vision nie działa na tej maszynie")
    }

    private let bundleID = "com.jakubmusialowski.PDFToMarkdown"

    private func openFromFinder(_ names: [String], with application: URL) async throws {
        let urls = names.map { URL(filePath: "\(samples)/\($0)") }
        _ = try await NSWorkspace.shared.open(urls, withApplicationAt: application, configuration: .init())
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

    /// Pierwsza konwersja na świeżej maszynie czeka na wczytanie modelu Vision.
    private func waitForSource() -> String {
        // Aplikacja pamięta ostatni widok, także z poprzedniego testu.
        let sourceButton = app.radioButtons["Źródło"]
        XCTAssertTrue(sourceButton.waitForExistence(timeout: 300), "Brak wyniku konwersji")
        sourceButton.click()
        XCTAssertTrue(app.textViews.firstMatch.waitForExistence(timeout: 5), "Brak źródła Markdown")
        return sourceText ?? ""
    }

    /// Wiersz formularza podpisuje przycisk osobnym tekstem, więc szukamy go po kolejności: OCR, Tabele, Obrazy.
    private func choose(_ name: String, in picker: Int) {
        app.popUpButtons.element(boundBy: picker).click()
        app.menuItems[name].click()
    }

    private func showPreview() {
        app.radioButtons["Podgląd"].click()
        // Te same słowa są w PDF obok, więc o przełączeniu świadczy zniknięcie edytora.
        XCTAssertTrue(app.textViews.firstMatch.waitForNonExistence(timeout: 5), "Podgląd się nie włączył")
    }

    /// SwiftUI podaje tekst raz jako etykietę, raz jako wartość elementu.
    private func text(startingWith prefix: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", prefix, prefix)).firstMatch
    }

    private func waitUntil(_ condition: () -> Bool) -> Bool {
        let deadline = Date(timeIntervalSinceNow: 60)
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
