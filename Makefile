# Common tasks for AndroidKit (iOS APIs for Swift on Android, starting with UIKit) and its HelloUIKit example app.
# Run `make` or `make help` to list them. Builds run in the Android build container (`make builder`),
# as the package only builds for Linux and Android; `stubs`, `apk` packaging and adb run on the Mac.

EXAMPLE      := HelloUIKit
APP_ID       := com.soumyamahunt.hellouikit
ACTIVITY     := com.soumyamahunt.androidkit.UIKitActivity
CONFIG       ?= debug
FILTER       ?=
# make test SANITIZE=thread runs the tests under ThreadSanitizer, built apart in .build/thread.
SANITIZE     ?=

# Set these in the environment or on the command line. Blank values fall back to the defaults; a leading
# ~ is expanded, as the paths are quoted in recipes.
ANDROID_HOME := $(patsubst ~/%,$(HOME)/%,$(or $(ANDROID_HOME),$(HOME)/Library/Android/sdk))
ANDROID_NDK  := $(patsubst ~/%,$(HOME)/%,$(or $(ANDROID_NDK),$(ANDROID_HOME)/ndk/30.0.16248370))
DEVICE       := $(or $(DEVICE),emulator-5554)
AVD          := $(or $(AVD),Medium_Phone_API_36.1)

# The build container: the open-source Swift toolchain plus the Swift Android SDK (Docker/Dockerfile).
# The host's NDK is mounted read-only at /ndk and the repo at /src.
SWIFT_RELEASE := 6.4.3
BUILDER_IMAGE := androidkit-builder:$(SWIFT_RELEASE)
SDK_BUNDLE    := swift-$(SWIFT_RELEASE)-RELEASE_android.artifactbundle.tar.gz
SDK_URL       := https://download.swift.org/swift-$(SWIFT_RELEASE)-release/android-sdk/swift-$(SWIFT_RELEASE)-RELEASE/$(SDK_BUNDLE)
SDK_SHA256    := a78839edf4ec161e03b9f1e22a0ef94e565ece3f3ce5c03e3c79246c6b71f0a9
SDK_CACHE     := Docker/cache/$(SDK_BUNDLE)
# ANDROIDKIT_OPTIMIZE_DEBUG=1 makes Package.swift compile the CPU drawing targets with -O in debug builds.
# ThreadSanitizer turns ASLR off for its process, which Docker's default seccomp profile forbids.
DOCKER_ARGS    = --rm $(if $(filter thread,$(SANITIZE)),--security-opt seccomp=unconfined) -e ANDROIDKIT_OPTIMIZE_DEBUG=1 -v "$(ANDROID_NDK)":/ndk:ro -v "$(CURDIR)":/src -w /src
DOCKER         = docker run $(DOCKER_ARGS) $(BUILDER_IMAGE)
DOCKER_IT      = docker run -it $(DOCKER_ARGS) $(BUILDER_IMAGE)

ANDROID_TRIPLE := aarch64-unknown-linux-android30
SWIFT_BUILD    := swift build --build-system native
LINUX_SCRATCH  ?= .build/linux
ANDROID_SCRATCH ?= .build/android
HELLO_SCRATCH  ?= .build/hello-android
HELLO_BIN       = $(HELLO_SCRATCH)/$(ANDROID_TRIPLE)/$(CONFIG)/$(EXAMPLE)
APK_LIBS       := build/apk/$(EXAMPLE)/libs
APK            := build/$(EXAMPLE).apk
MANIFEST       := Examples/$(EXAMPLE)/Android/AndroidManifest.xml

ADB             = "$(ANDROID_HOME)/platform-tools/adb" -s $(DEVICE)
FONTS_DIR      := build/fonts
STUB_REPORT    := build/stubgen-report.txt
STUBGEN         = swift run -c release --package-path Tools/UIKitStubGen UIKitStubGen --root .

.DEFAULT_GOAL := help

.PHONY: help builder container dock symbols stubs stub-values coverage shaders build build-android test test-fonts example-android apk emulator install run stop logs screenshot clean reset

help: ## List available tasks
	@grep -hE '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-16s\033[0m %s\n", $$1, $$2}'
	@printf '\n  Options: CONFIG=$(CONFIG) (debug|release)  FILTER=<test filter>  DEVICE=$(DEVICE)  AVD=$(AVD)  VALIDATION=1\n'
	@printf '           THEME=<theme name> or THEME_FILE=<theme.json>  (apk, install, run)\n'
	@printf '           ANDROID_HOME=$(ANDROID_HOME)  ANDROID_NDK=$(ANDROID_NDK)\n'

# --- Build container -------------------------------------------------------------------------------

# The Swift Android SDK is downloaded on the host, as containers behind a TLS-inspecting proxy can't
# reach swift.org, and checked against its known checksum.
$(SDK_CACHE):
	@mkdir -p $(dir $@)
	curl -fL --retry 3 -o $@.part $(SDK_URL)
	@echo "$(SDK_SHA256)  $@.part" | shasum -a 256 -c - || { rm -f $@.part; exit 1; }
	@mv $@.part $@

builder: $(SDK_CACHE) ## Build the build container image: Swift and its Android SDK (downloaded to Docker/cache)
	docker build --build-arg SWIFT_RELEASE=$(SWIFT_RELEASE) -t $(BUILDER_IMAGE) Docker

container:
	@docker info >/dev/null 2>&1 || { echo "Docker isn't running: start it (colima start)"; exit 1; }
	@docker image inspect $(BUILDER_IMAGE) >/dev/null 2>&1 || { echo "No $(BUILDER_IMAGE) image: run make builder"; exit 1; }
	@test -d "$(ANDROID_NDK)" || { echo "No NDK at $(ANDROID_NDK): install NDK r30 or set ANDROID_NDK"; exit 1; }

dock: container ## Run CMD="..." in the build container, or open a shell there without CMD
	@if [ -n "$$CMD" ]; then $(DOCKER) bash -c "$$CMD"; else $(DOCKER_IT) bash; fi

# --- API surface -----------------------------------------------------------------------------------

# The generator reads UIKit's graphs from the iOS SDK (Xcode) and, to know what Android already has, the
# Swift Android SDK's stdlib, Foundation and Dispatch graphs (extracted in the container).
SYMBOLS_DIR    ?= build/symbols
IOS_MODULES    := UIKit UIUtilities
ANDROID_MODULES := Swift Foundation FoundationEssentials FoundationInternationalization Dispatch Android Observation Synchronization

symbols: container ## Extract the iOS and Android symbol graphs into build/symbols, which make stubs reads (needs Xcode)
	@mkdir -p $(SYMBOLS_DIR)/ios $(SYMBOLS_DIR)/android
	@sdk=$$(xcrun --sdk iphoneos --show-sdk-path) && ver=$$(xcrun --sdk iphoneos --show-sdk-version) && \
	for m in $(IOS_MODULES); do \
		echo "iOS $$m"; \
		xcrun --sdk iphoneos swift-symbolgraph-extract -module-name $$m -target arm64-apple-ios$$ver -sdk "$$sdk" \
			-minimum-access-level public -output-dir $(SYMBOLS_DIR)/ios || exit 1; \
	done
	@$(DOCKER) bash -c 'b=$$(echo $$HOME/.swiftpm/swift-sdks/*_android.artifactbundle/swift-android) && \
		for m in $(ANDROID_MODULES); do echo "Android $$m"; \
			swift-symbolgraph-extract -module-name $$m -target aarch64-unknown-linux-android23 -sdk $$b/ndk-sysroot \
				-resource-dir $$b/swift-resources/usr/lib/swift-aarch64 -minimum-access-level public \
				-output-dir $(SYMBOLS_DIR)/android || exit 1; \
		done'

stubs: ## Regenerate UIKit's API stubs from build/symbols (on the Mac; needs Xcode)
	$(STUBGEN)

stub-values: ## Regenerate build/symbols/values.json, the real values of UIKit's constants (on the Mac)
	$(STUBGEN) --dump-values

coverage: ## Show how much of UIKit's API is implemented, from build/stubgen-report.txt
	@test -f $(STUB_REPORT) || { echo "No $(STUB_REPORT): run make stubs"; exit 1; }
	@awk -F'[ ,]+' '/^types / { s = $$5; r = $$9; h = $$12; t = s + r + h; \
		printf "%s\n%d of %d members work (%.1f%%): %d hand-written, %d generated with real values; %d stubs trap.\n", \
		$$0, r + h, t, 100 * (r + h) / t, h, r, s } /^Skipped/ { print }' $(STUB_REPORT)

# glslc comes from ANDROID_NDK when it has one, else the script picks the newest NDK in ANDROID_HOME.
GLSLC ?= $(firstword $(wildcard $(ANDROID_NDK)/shader-tools/*/glslc))

shaders: ## Compile Shaders/ to SPIR-V in Sources/VulkanRenderer/Shaders.swift (Scripts/compile-shaders.sh)
	ANDROID_HOME="$(ANDROID_HOME)" GLSLC="$(GLSLC)" bash Scripts/compile-shaders.sh

# --- Build and test (in the container) -------------------------------------------------------------

build: container ## Build the package for Linux (CONFIG=debug|release)
	$(DOCKER) $(SWIFT_BUILD) -c $(CONFIG) --scratch-path $(LINUX_SCRATCH)

build-android: container ## Build the package for Android arm64 (CONFIG=debug|release)
	$(DOCKER) $(SWIFT_BUILD) -c $(CONFIG) --swift-sdk $(ANDROID_TRIPLE) --scratch-path $(ANDROID_SCRATCH)

# Suites run in parallel, but those that share UIKit's global state run one test at a time (SharedStateTests).
test: container ## Run the tests on Linux (FILTER=<suite or test> to pick some, SANITIZE=thread to find data races)
	$(DOCKER) swift test --build-system native --scratch-path $(if $(SANITIZE),.build/$(SANITIZE) --sanitize=$(SANITIZE),$(LINUX_SCRATCH)) $(if $(FILTER),--filter '$(FILTER)')

test-fonts: ## Copy Roboto and Noto Color Emoji from the device into build/fonts, for the TextEngine tests
	@mkdir -p $(FONTS_DIR)
	$(ADB) pull /system/fonts/Roboto-Regular.ttf $(FONTS_DIR)/
	$(ADB) pull /system/fonts/NotoColorEmoji.ttf $(FONTS_DIR)/

# --- Example app on a device -----------------------------------------------------------------------

# The app's theme: THEME=material picks one by name, THEME_FILE=mytheme.json one written as JSON. Not both.
THEME        ?=
THEME_FILE   ?=
# They reach the scripts through the environment, so spaces and quotes in them survive.
export THEME THEME_FILE

# VALIDATION=1 packages Khronos' Vulkan validation layer (its official Android build, downloaded on the host
# and checked against its known checksum, kept in the git-ignored Docker/cache) and marks the APK
# debuggable. VulkanPresenter then enables the layer and logs its messages to logcat under the UIKit tag.
VALIDATION   ?=
VVL_VERSION  := 1.4.363.1
VVL_ARCHIVE  := android-binaries-$(VVL_VERSION).tar.gz
VVL_URL      := https://github.com/KhronosGroup/Vulkan-ValidationLayers/releases/download/vulkan-sdk-$(VVL_VERSION)/$(VVL_ARCHIVE)
VVL_SHA256   := aa7fe1124e6f3514d3d5f355c168cf35f0ab833689e50516eb98ac60a8e1e208
VVL_CACHE    := Docker/cache/$(VVL_ARCHIVE)
VVL_LIB      := Docker/cache/vvl-$(VVL_VERSION)/libVkLayer_khronos_validation.so

$(VVL_CACHE):
	@mkdir -p $(dir $@)
	curl -fL --retry 3 -o $@.part $(VVL_URL)
	@echo "$(VVL_SHA256)  $@.part" | shasum -a 256 -c - || { rm -f $@.part; exit 1; }
	@mv $@.part $@

$(VVL_LIB): $(VVL_CACHE)
	@mkdir -p $(dir $@)
	@lib=$$(tar -tzf $< | grep 'arm64-v8a/libVkLayer_khronos_validation.so$$' | head -1) && test -n "$$lib" \
		&& tar -xzf $< -O "$$lib" > $@.part && mv $@.part $@ || { rm -f $@.part; echo "No arm64 layer in $<"; exit 1; }

example-android: container ## Build HelloUIKit for Android without packaging it (CONFIG=debug|release)
	$(DOCKER) $(SWIFT_BUILD) -c $(CONFIG) --swift-sdk $(ANDROID_TRIPLE) --package-path Examples/$(EXAMPLE) \
		--scratch-path $(HELLO_SCRATCH)

apk: container $(if $(VALIDATION),$(VVL_LIB)) ## Build HelloUIKit and package it as build/HelloUIKit.apk (CONFIG=release for speed; VALIDATION=1 adds Vulkan validation; THEME=material or THEME_FILE=mytheme.json picks its theme)
	@bash Scripts/theme-asset.sh
	$(DOCKER) bash -c '$(SWIFT_BUILD) -c $(CONFIG) --swift-sdk $(ANDROID_TRIPLE) --package-path Examples/$(EXAMPLE) \
		--scratch-path $(HELLO_SCRATCH) && bash Scripts/collect-libs.sh $(HELLO_BIN) $(APK_LIBS) strip'
	ANDROID_HOME="$(ANDROID_HOME)" $(if $(VALIDATION),EXTRA_LIBS="$(VVL_LIB)" DEBUGGABLE=1) \
		bash Scripts/package-apk.sh $(MANIFEST) $(APK_LIBS) - $(APK)

emulator: ## Start the Android emulator (AVD=...) in the background and wait for it to boot
	@mkdir -p build
	nohup "$(ANDROID_HOME)/emulator/emulator" -avd "$(AVD)" >build/emulator.log 2>&1 &
	$(ADB) wait-for-device shell 'while [ "$$(getprop sys.boot_completed)" != 1 ]; do sleep 1; done'

install: apk ## Build the APK and install it on DEVICE
	$(ADB) install -r $(APK)

run: install ## Build, install and launch HelloUIKit on DEVICE
	$(ADB) shell am start -S -n $(APP_ID)/$(ACTIVITY)

stop: ## Quit HelloUIKit on DEVICE
	-$(ADB) shell am force-stop $(APP_ID)

logs: ## Stream UIKit's and the Swift runtime's logs, and crashes, from DEVICE
	$(ADB) logcat -v time -s UIKit SwiftRuntime AndroidRuntime DEBUG libc

screenshot: ## Save DEVICE's screen to build/screenshot.png
	@mkdir -p build
	$(ADB) exec-out screencap -p > build/screenshot.png
	@echo "Wrote build/screenshot.png"

# --- Cleanup ---------------------------------------------------------------------------------------

clean: ## Remove build products (.build, build/apk, the APK); keeps build/symbols and build/fonts
	rm -rf .build build/apk $(APK)

reset: clean ## Also remove the stub generator's build and the build container image (make builder remakes it)
	rm -rf Tools/UIKitStubGen/.build Examples/$(EXAMPLE)/.build .swiftpm
	-docker image rm $(BUILDER_IMAGE)
