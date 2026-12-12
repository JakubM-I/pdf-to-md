# PDF to Markdown

Natywna aplikacja na macOS (SwiftUI) do konwersji plików PDF na czysty Markdown.
Działa w pełni lokalnie i korzysta z frameworków Apple: PDFKit, Vision, a w przyszłości Foundation Models.

Analiza problemów, które aplikacja ma rozwiązywać: [docs/analiza-potrzeb.md](docs/analiza-potrzeb.md).
Zakres wersji 1.0 i układ okna: [docs/funkcjonalnosci.md](docs/funkcjonalnosci.md).

## Wymagania

- macOS 26 lub nowszy
- Xcode 26 lub nowszy, ustawiony jako aktywny i z zaakceptowaną licencją:
  ```bash
  sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
  sudo xcodebuild -license accept
  ```
- [XcodeGen](https://github.com/yonaskolb/XcodeGen): `brew install xcodegen`

## Szybki start

```bash
make project   # generuje PDFToMarkdown.xcodeproj z project.yml
make open      # otwiera projekt w Xcode
make test      # testy logiki konwersji
make run       # buduje i uruchamia aplikację
```

## Testy

Testy logiki (`make test`) działają w tle. Testy interfejsu (`make uitest`) przejmują mysz i klawiaturę,
więc uruchamia je GitHub Actions po każdym pushu na macOS 26 i 27, a zrzuty ekranu trafiają do artefaktów `zrzuty-…`.
Korzystają z plików generowanych przez `Scripts/make-sample-pdfs.swift`. Repozytorium jest publiczne,
więc prawdziwych dokumentów do niego nie dodajemy.

Plik `.xcodeproj` nie jest w repozytorium. Źródłem prawdy jest `project.yml`,
a projekt generujemy ponownie po każdej zmianie struktury (nowe pliki, ustawienia, targety).

## Struktura

```
App/Model/                   Kolejka plików, opcje i przebieg konwersji
App/Views/                   Widoki SwiftUI według projektów z MagicPath
Packages/PDFToMarkdownCore/  Logika konwersji jako pakiet Swift, testowana bez UI
UITests/                     Testy interfejsu (XCUITest)
design/                      Zasady pracy z projektami z MagicPath
docs/                        Analizy i dokumentacja
project.yml                  Definicja projektu Xcode (XcodeGen)
```

## Architektura konwersji

Aplikacja korzysta tylko z protokołu `ConversionEngine`. Implementacje:

| Silnik | Status | Opis |
| --- | --- | --- |
| `VisionEngine` | domyślny | Vision rozpoznaje układ strony (akapity, listy, proste tabele, kolumny), a tekst pochodzi z warstwy PDF albo, w skanach, z OCR. Poziomy nagłówków wynikają z rozmiarów pisma |
| `PDFKitTextEngine` | punkt odniesienia | Sam tekst warstwy PDF i porządkowanie, bez rozpoznawania struktury |
| Foundation Models | planowany | Lokalny model do korekty nagłówków i opisów obrazów |
