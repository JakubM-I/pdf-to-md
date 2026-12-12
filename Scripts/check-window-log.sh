#!/bin/bash
# Sprawdza w logu systemowym, czy okno nie zamyka się, gdy działająca aplikacja dostaje pliki z Findera.
# Przerwa trwa ułamek sekundy, a numer okna się nie zmienia, więc test interfejsu jej nie widzi.
set -euo pipefail
log show --info --last 30m --style compact --predicate 'process == "PDFToMarkdown" AND (eventMessage CONTAINS "finishing close" OR eventMessage CONTAINS "RECEIVED:(aevt,odoc" OR eventMessage CONTAINS "order window front")' |
awk '
    match($0, /PDFToMarkdown\[[0-9]+/) { pid = substr($0, RSTART, RLENGTH) }
    /order window front/ { shown[pid] = 1 }
    /RECEIVED:\(aevt,odoc/ && shown[pid] { opened[pid] = 1; checked++ }
    /SwiftUI.AppKitWindow.*finishing close/ && opened[pid] { print "Okno zamknięte po otwarciu pliku: " $0; failed = 1 }
    END {
        if (!checked) { print "W logu nie ma otwarcia pliku w działającej aplikacji"; exit 1 }
        print "Sprawdzone otwarcia: " checked
        exit failed
    }'
