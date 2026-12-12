# Funkcjonalności i układ aplikacji

Ustalenia z 12.12.2026. Numery w nawiasach odnoszą się do punktów z [analizy potrzeb](analiza-potrzeb.md).

## Układ okna

Jedno okno w trzech kolumnach (`NavigationSplitView` z inspektorem):

| Panel boczny | Treść | Inspektor (chowany) |
| --- | --- | --- |
| Kolejka plików ze statusem (oczekuje, w trakcie, gotowe, błąd), przycisk dodawania | Podgląd wybranego pliku: PDF po lewej, Markdown po prawej, przewijane razem stronami | Opcje konwersji wybranego pliku. Zmiana opcji od razu przelicza wynik |

- Puste okno pokazuje strefę upuszczania plików.
- Panel Markdown ma przełącznik: źródło (edytowalne) albo widok sformatowany.
- Na pasku narzędzi są akcje: dodaj pliki, konwertuj, eksportuj, kopiuj Markdown i pokaż lub ukryj inspektor.

## Zakres wersji 1.0

1. **Import:** przeciąganie plików do okna, wybór z dysku, kilka plików naraz w kolejce.
2. **Konwersja lokalna (bez sieci):**
   - tekst z warstwy PDF (PDFKit) oraz OCR skanów (Vision) (8);
   - rozpoznawanie nagłówków, list i tabel (1, 7);
   - kolejność czytania przy układzie wielokolumnowym (2);
   - usuwanie powtarzających się nagłówków, stopek i numerów stron (3);
   - łączenie wyrazów przeniesionych łącznikiem i scalanie linii w akapity (4).
3. **Obrazy:** zapis do podkatalogu `_assets/` z linkami względnymi albo pomijanie obrazów. Bez base64 (5).
4. **Opcje w inspektorze:** tabele jako Markdown albo HTML (1), obsługa obrazów, zakres stron, OCR (automatycznie, zawsze, nigdy), usuwanie nagłówków i stopek.
5. **Edycja przed zapisem:** poprawki Markdowna w panelu źródła.
6. **Eksport:** plik `.md` z katalogiem `_assets/`, eksport wszystkich gotowych plików z kolejki, kopiowanie do schowka.
7. **Pliki z hasłem:** chroniony plik dostaje w kolejce status błędu, a hasło wpisuje się w oknie aplikacji. Hasła nie zapisujemy.

### Reguły

- Ponowna konwersja zastępuje ręczne poprawki, więc przy zmianie opcji aplikacja najpierw pyta, czy je zachować.
- Gdy eksportowany plik już istnieje, użytkownik wybiera: zachowaj oba (domyślnie), zastąp albo pomiń.

## Później

- Dopracowanie wyniku lokalnym modelem Foundation Models: korekta hierarchii nagłówków, opisy alternatywne obrazów (5, 7).
- Wzory matematyczne jako LaTeX (6).
- Szybka czynność w Finderze, integracja ze Skrótami (App Intents), rozszerzenie Udostępnij.
- Profile eksportu (np. Obsidian, RAG).
