# Liova developer commands. Run `make help` for the list.

PROJECT       := Liova.xcodeproj
SCHEME        := Liova
CONFIG        ?= Debug
DERIVED       := build
APP           := $(DERIVED)/Build/Products/$(CONFIG)/Liova.app
# Release CLIs are universal; Debug builds only the current Mac's architecture (faster).
CLI_ARCHS     := $(if $(filter Release,$(CONFIG)),--arch arm64 --arch x86_64,)
PACKAGE_DIR   := Packages/LiovaKit
MRA_SRC       := Vendor/mediaremote-adapter
MRA_BUILD     := $(DERIVED)/vendor/mra
MRA_FRAMEWORK := $(MRA_BUILD)/MediaRemoteAdapter.framework
# Signs with the local "Liova Development" certificate when it exists (create it once with
# `make dev-cert`), so macOS keeps permissions such as Accessibility across rebuilds.
# Otherwise ad-hoc ("-"). Override with: make run SIGN_IDENTITY="..."
SIGN_IDENTITY ?= $(shell security find-identity -v -p codesigning 2>/dev/null | grep -q '"Liova Development"' && echo "Liova Development" || echo "-")

# Set VERSION to stamp a release, e.g. `make release VERSION=0.2.0`.
VERSION       ?=

# Release builds for any Mac, so it's universal (project.yml). A destination naming an
# architecture builds only that one, whatever ARCHS says: every release up to 1.8.2 came
# from an Apple Silicon runner as arm64 only and wouldn't open on Intel. Debug builds only
# this Mac's architecture (faster).
comma         := ,
DESTINATION   := $(if $(filter Release,$(CONFIG)),generic/platform=macOS,platform=macOS$(comma)arch=$(shell uname -m))

XCODEBUILD := xcodebuild -project $(PROJECT) -scheme $(SCHEME) -configuration $(CONFIG) \
	-derivedDataPath $(DERIVED) -destination '$(DESTINATION)' \
	CODE_SIGN_IDENTITY="$(SIGN_IDENTITY)" $(if $(VERSION),MARKETING_VERSION=$(VERSION),)

.PHONY: help setup project vendor dev-cert build bundle-cli release run perf cli site test test-intel lint format format-check clean

help: ## Show this help
	@grep -E '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*## "}; {printf "  \033[36m%-13s\033[0m %s\n", $$1, $$2}'

setup: ## Check tools and generate the Xcode project
	@for tool in xcodebuild xcodegen swiftlint swiftformat cmake; do \
		command -v $$tool >/dev/null || { echo "Missing $$tool. Run: brew install xcodegen swiftlint swiftformat cmake"; exit 1; }; \
	done
	@$(MAKE) --no-print-directory project

project: vendor ## Regenerate Liova.xcodeproj from project.yml
	xcodegen generate --quiet

dev-cert: ## Create a local code-signing certificate so permissions survive rebuilds
	./scripts/create-dev-cert.sh

vendor: $(MRA_FRAMEWORK) ## Build vendored dependencies (Now Playing adapter)

$(MRA_FRAMEWORK): $(shell find $(MRA_SRC) -type f)
	cmake -S $(MRA_SRC) -B $(MRA_BUILD) -DCMAKE_BUILD_TYPE=Release -Wno-dev > /dev/null
	cmake --build $(MRA_BUILD) --config Release --target MediaRemoteAdapter > /dev/null
	@touch $@

build: project ## Build the app
	$(XCODEBUILD) build -quiet

bundle-cli: ## Put the `liova` CLI inside the built app (Contents/Helpers) and re-sign it
	swift build --package-path $(PACKAGE_DIR) --product liova -c release $(CLI_ARCHS) --quiet
	@mkdir -p "$(APP)/Contents/Helpers"
	@cp "$$(swift build --package-path $(PACKAGE_DIR) -c release $(CLI_ARCHS) --show-bin-path)/liova" "$(APP)/Contents/Helpers/liova"
	@codesign --force --options runtime -s "$(SIGN_IDENTITY)" "$(APP)/Contents/Helpers/liova"
	@codesign --force --preserve-metadata=entitlements,requirements,flags,runtime -s "$(SIGN_IDENTITY)" "$(APP)"
	@codesign --verify --deep --strict "$(APP)" && echo "Bundled liova into $(APP)"

release: ## Build a universal release DMG: make release VERSION=0.2.0
	@test -n "$(VERSION)" || { echo "Usage: make release VERSION=x.y.z"; exit 2; }
	$(MAKE) --no-print-directory build bundle-cli CONFIG=Release VERSION=$(VERSION) SIGN_IDENTITY=-
	@# Never ship an app that only opens on one kind of Mac.
	@archs="$$(lipo -archs "$(DERIVED)/Build/Products/Release/Liova.app/Contents/MacOS/Liova")"; \
	for arch in arm64 x86_64; do \
		case " $$archs " in *" $$arch "*) ;; \
		*) echo "error: Liova.app is built for $$archs, not $$arch; a release must be universal"; exit 1 ;; esac; \
	done
	scripts/release/sign-app.sh "$(DERIVED)/Build/Products/Release/Liova.app" "$(SIGN_IDENTITY)"
	scripts/release/make-dmg.sh "$(DERIVED)/Build/Products/Release/Liova.app" "$(VERSION)" "$(DERIVED)/release"

run: build bundle-cli ## Build and launch the app (restarts a running copy)
	-@pkill -x Liova 2>/dev/null; true
	@# Wait (up to 5 s) for the old copy to finish quitting, or `open` fails with -600.
	@for _ in $$(seq 50); do pgrep -x Liova >/dev/null || break; sleep 0.1; done
	open "$(APP)"

perf: ## Measure a Release build against the performance budget (docs/PERFORMANCE.md)
	$(MAKE) --no-print-directory build CONFIG=Release
	@mkdir -p $(DERIVED)
	swiftc -O scripts/perf/liova-perf.swift -o $(DERIVED)/liova-perf
	$(DERIVED)/liova-perf "$(DERIVED)/Build/Products/Release/Liova.app" $(PERF_ARGS)

cli: ## Build the `liova` command-line tool (universal: Apple Silicon + Intel) into build/cli/liova
	swift build --package-path $(PACKAGE_DIR) --product liova -c release --arch arm64 --arch x86_64
	@mkdir -p $(DERIVED)/cli
	@cp "$$(swift build --package-path $(PACKAGE_DIR) -c release --arch arm64 --arch x86_64 --show-bin-path)/liova" $(DERIVED)/cli/liova
	@codesign --force -s "$(SIGN_IDENTITY)" $(DERIVED)/cli/liova 2>/dev/null || true
	@echo "Built $(DERIVED)/cli/liova. Try: $(DERIVED)/cli/liova ping"

site: ## Run the website locally with live reload (site/README.md)
	cd site && pnpm install && pnpm dev

test: ## Run package unit tests
	swift test --package-path $(PACKAGE_DIR)

test-intel: ## Run the package tests as Intel (x86_64) code under Rosetta
	arch -x86_64 swift test --package-path $(PACKAGE_DIR) --arch x86_64

lint: ## Lint with SwiftLint (strict)
	swiftlint lint --strict --quiet

format: ## Format code in place with SwiftFormat
	swiftformat .

format-check: ## Fail if code isn't formatted
	swiftformat --lint .

clean: ## Remove build output and the generated project
	rm -rf $(DERIVED) $(PROJECT) $(PACKAGE_DIR)/.build
