.PHONY: project build release test uitest lint format run clean tokens icon banner dmg-background gallery design-previews demo

project:            ## Generate Tawny.xcodeproj from project.yml
	xcodegen generate

build: project      ## Build the app (Debug, ad-hoc signed)
	xcodebuild -project Tawny.xcodeproj -scheme Tawny -configuration Debug -destination 'platform=macOS' \
		-derivedDataPath build CODE_SIGNING_ALLOWED=NO build
	@# A linker-only signature (identifier "Tawny", Info.plist not bound) makes macOS refuse notification
	@# permission outright. No hardened runtime: it would reject Xcode's separate Tawny.debug.dylib.
	codesign --force --deep --timestamp=none --sign - --entitlements Tawny/Tawny.entitlements build/Build/Products/Debug/Tawny.app

RELEASE_APP = build/Release/Build/Products/Release/Tawny.app

release: project    ## Build build/Tawny.dmg for a GitHub release (universal; ad-hoc signed unless SIGN_IDENTITY is set, see scripts/package-release.sh)
	xcodebuild -project Tawny.xcodeproj -scheme Tawny -configuration Release -destination 'platform=macOS' \
		-derivedDataPath build/Release ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO clean build
	scripts/package-release.sh $(RELEASE_APP) build/Tawny.dmg

test:               ## Run package unit tests
	swift test --package-path Packages/TawnyKit

lint:               ## Lint, check formatting, check generated tokens are current
	swiftlint --strict
	swiftformat --lint .
	swift scripts/gen-tokens.swift --check

tokens:             ## Regenerate TawnyDesign tokens from design/tokens.json
	swift scripts/gen-tokens.swift

icon:               ## Redraw the app icon (Tawny/Assets.xcassets/AppIcon.appiconset) from the app's own owl
	mkdir -p build
	xcrun swiftc -o build/gen-app-icon scripts/app-icon/main.swift $(addprefix Packages/TawnyKit/Sources/TawnyDesign/Components/,OwlDrawing.swift SVGPath.swift)
	build/gen-app-icon

banner:             ## Redraw the README banners and the social preview (screenshots/) from the app's own owl
	mkdir -p build
	xcrun swiftc -o build/gen-banner scripts/banner/main.swift $(addprefix Packages/TawnyKit/Sources/TawnyDesign/Components/,OwlDrawing.swift SVGPath.swift)
	build/gen-banner

dmg-background:     ## Redraw the background of the download's window (scripts/dmg) from the app's own owl
	mkdir -p build
	xcrun swiftc -o build/gen-dmg-background scripts/dmg/main.swift $(addprefix Packages/TawnyKit/Sources/TawnyDesign/Components/,OwlDrawing.swift SVGPath.swift)
	build/gen-dmg-background

gallery: build      ## Open the debug design gallery (every component, Light and Dark)
	open build/Build/Products/Debug/Tawny.app --args -TawnyDesignGallery

demo: build         ## Open the popover with fixture repositories (SCENARIO=mixed|clean|empty|loading|edge|stress|groups|graph|merge)
	open build/Build/Products/Debug/Tawny.app --args -TawnyDemo $(or $(SCENARIO),mixed) -TawnyOpenPopoverOnLaunch

design-previews:    ## Render the design's HTML previews to build/design-previews (needs Chrome)
	scripts/render-design-previews.sh

format:             ## Apply formatting
	swiftformat .

run: build          ## Build and launch the app
	open build/Build/Products/Debug/Tawny.app

clean:
	rm -rf build Packages/TawnyKit/.build Tawny.xcodeproj

uitest: project     ## Run UI tests against the real app (needs UI automation permission)
	xcodebuild -project Tawny.xcodeproj -scheme Tawny -destination 'platform=macOS' \
		-derivedDataPath build test
