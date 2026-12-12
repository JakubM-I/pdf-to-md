DEVELOPER_DIR ?= /Applications/Xcode.app/Contents/Developer
export DEVELOPER_DIR

SCHEME := PDFToMarkdown
DERIVED := build/DerivedData

SAMPLES := /Users/Shared/pdf-to-md-uitests

.PHONY: project build test test-core uitest open run clean

project: ## Generuje PDFToMarkdown.xcodeproj z project.yml
	xcodegen generate

build: project ## Buduje aplikację (Debug)
	xcodebuild -project $(SCHEME).xcodeproj -scheme $(SCHEME) -configuration Debug \
		-derivedDataPath $(DERIVED) build

test-core: ## Testy pakietu PDFToMarkdownCore
	swift test --package-path Packages/PDFToMarkdownCore

test: test-core

# Przejmuje mysz i klawiaturę, dlatego na co dzień uruchamiamy to w GitHub Actions.
uitest: project ## Testy interfejsu na przykładowych plikach PDF
	rm -rf $(SAMPLES) build/UITests.xcresult
	mkdir -p $(SAMPLES)/eksport
	swift Scripts/make-sample-pdfs.swift $(SAMPLES)
	xcodebuild -project $(SCHEME).xcodeproj -scheme $(SCHEME) -derivedDataPath $(DERIVED) \
		-resultBundlePath build/UITests.xcresult test

open: project ## Otwiera projekt w Xcode
	open $(SCHEME).xcodeproj

run: build ## Buduje i uruchamia aplikację
	open $(DERIVED)/Build/Products/Debug/$(SCHEME).app

clean:
	rm -rf build $(SCHEME).xcodeproj Packages/PDFToMarkdownCore/.build
