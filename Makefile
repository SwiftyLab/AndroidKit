# Common tasks for AndroidKit (iOS APIs for Swift on Android, starting with UIKit) and its HelloUIKit example app.
# Run `make` or `make help` to list them. Builds run in the Android build container (`make builder`),
# as the package only builds for Linux and Android; `stubs`, `apk` packaging and adb run on the Mac.

# EXAMPLE=FrameworksDemo picks the other example app; its package name is com.soumyamahunt.<example in lowercase>.
EXAMPLE      := HelloUIKit
EXAMPLE_ID   := $(shell echo '$(EXAMPLE)' | tr '[:upper:]' '[:lower:]')
APP_ID       := com.soumyamahunt.$(EXAMPLE_ID)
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

# GitHub's KVM emulators run the x86_64 APK. Keep its libraries separate from local arm64 builds.
ANDROID_ARCH   ?= aarch64
ARCH_SUFFIX    := $(if $(filter x86_64,$(ANDROID_ARCH)),-x86_64)
ANDROID_TRIPLE := $(ANDROID_ARCH)-unknown-linux-android30
API_SCRATCH    := .build/device-tests-android$(ARCH_SUFFIX)
API_DEBUG       = $(API_SCRATCH)/$(ANDROID_TRIPLE)/debug
API_BIN         = $(API_DEBUG)/AndroidKitPackageTests.xctest
API_DIR        := build/device-tests$(ARCH_SUFFIX)
SWIFT_BUILD    := swift build --build-system native
LINUX_SCRATCH  ?= .build/linux
ANDROID_SCRATCH ?= .build/android
SWIFT_JAVA     ?=
HELLO_SCRATCH  ?= .build/$(if $(filter HelloUIKit,$(EXAMPLE)),hello,$(EXAMPLE_ID))-android$(ARCH_SUFFIX)$(if $(SWIFT_JAVA),-java)
HELLO_BIN       = $(HELLO_SCRATCH)/$(ANDROID_TRIPLE)/$(CONFIG)/$(EXAMPLE)
APK_LIBS       := build/apk/$(EXAMPLE)/libs$(ARCH_SUFFIX)
APK            := build/$(EXAMPLE).apk
MANIFEST       := Examples/$(EXAMPLE)/Android/AndroidManifest.xml

ADB             = "$(ANDROID_HOME)/platform-tools/adb" -s $(DEVICE)
FONTS_DIR      := build/fonts
STUB_REPORT    := build/stubgen-report.txt
STUBGEN         = swift run -c release --package-path Tools/UIKitStubGen UIKitStubGen --root .
IBCODEGEN       = swift run --package-path Tools/IBCodegen ibcodegen
OBJC_MIGRATE    = swift run -c release --package-path Tools/ObjCMigrate objc-migrate

.DEFAULT_GOAL := help

.PHONY: help builder foundation gradle-builder gradle-container container dock symbols stubs stub-values ib-fixtures objc-migrate coverage shaders build build-android test test-tools test-fonts check-jni example-android apk emulator install run stop logs screenshot clean reset

help: ## List available tasks
	@grep -hE '^[a-zA-Z0-9_-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-16s\033[0m %s\n", $$1, $$2}'
	@printf '\n  Options: EXAMPLE=$(EXAMPLE) (HelloUIKit|FrameworksDemo|EmulatorTests)  CONFIG=$(CONFIG) (debug|release)  FILTER=<test filter>  DEVICE=$(DEVICE)  AVD=$(AVD)  VALIDATION=1\n'
	@printf '           THEME=<theme name> or THEME_FILE=<theme.json>  (apk, install, run)\n'
	@printf '           PACKAGING=gradle  DEPENDENCIES=<file>  RESOURCES=<paths>  INFO_PLIST=<file>  CA_BUNDLE=<pem>  SWIFT_JAVA=1  (apk, install, run)\n'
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

# The SDK's libFoundationEssentials.so, rebuilt with AndroidKit's patches (Docker/foundation): Swift 6.4's Foundation
# for Android always gives en_001 as Locale.current. The source is swift-foundation's tag for the SDK's release,
# downloaded on the host and checked against its known checksum. collect-libs.sh packages the rebuilt library
# instead of the SDK's when it's there; every apk builds it first.
FOUNDATION_SRC_URL    := https://github.com/swiftlang/swift-foundation/archive/refs/tags/swift-$(SWIFT_RELEASE)-RELEASE.tar.gz
FOUNDATION_SRC_SHA256 := 08479075c67dd30a2123e2a3cf3a821090c911451296570c214d7d693dc24faf
FOUNDATION_SRC        := Docker/cache/swift-foundation-$(SWIFT_RELEASE).tar.gz
FOUNDATION_LIBS       := Docker/cache/foundation-$(SWIFT_RELEASE)$(ARCH_SUFFIX)
FOUNDATION_LIB        := $(FOUNDATION_LIBS)/libFoundationEssentials.so

$(FOUNDATION_SRC):
	@mkdir -p $(dir $@)
	curl -fL --retry 3 -o $@.part $(FOUNDATION_SRC_URL)
	@echo "$(FOUNDATION_SRC_SHA256)  $@.part" | shasum -a 256 -c - || { rm -f $@.part; exit 1; }
	@mv $@.part $@

$(FOUNDATION_LIB): $(FOUNDATION_SRC) $(wildcard Docker/foundation/*.patch) Scripts/build-foundation.sh | container
	$(DOCKER) env ANDROID_ARCH=$(ANDROID_ARCH) bash Scripts/build-foundation.sh $(FOUNDATION_SRC) Docker/foundation $(FOUNDATION_LIBS)

foundation: $(FOUNDATION_LIB) ## Rebuild the SDK's libFoundationEssentials.so with AndroidKit's patches (Docker/foundation), which apk packages

# The Gradle packaging container: the build container plus a JDK and Gradle (Docker/Dockerfile.gradle). Gradle is
# downloaded on the host and checked against its known checksum, like the Swift SDK. The host's Android SDK is mounted
# read-only at /android-sdk, ~/.android (the debug key) at /root/.android, and CA_BUNDLE, a PEM file of more roots for a
# TLS-inspecting proxy, if set, for Gradle's downloads. Gradle keeps its downloads in .build/gradle.
GRADLE_VERSION := 9.9.4
GRADLE_ZIP     := gradle-$(GRADLE_VERSION)-bin.zip
GRADLE_URL     := https://services.gradle.org/distributions/$(GRADLE_ZIP)
GRADLE_SHA256  := b2e9488498a2495d12f499d55c9a16fc48b1961ef051d384e13276e333de9f9b
GRADLE_CACHE   := Docker/cache/$(GRADLE_ZIP)
GRADLE_IMAGE   := androidkit-gradle:$(SWIFT_RELEASE)
CA_BUNDLE      := $(patsubst ~/%,$(HOME)/%,$(CA_BUNDLE))
# KEYSTORE, if set, is mounted read-only at /keystore/ wherever it is on the host (the other paths the container reads,
# like RESOURCES and DEPENDENCIES, must be inside the repository, which is mounted at /src).
GRADLE_KEYSTORE = $(if $(KEYSTORE),$(abspath $(patsubst ~/%,$(HOME)/%,$(KEYSTORE))))
GRADLE_DOCKER   = docker run $(DOCKER_ARGS) -v "$(ANDROID_HOME)":/android-sdk:ro -v "$(HOME)/.android":/root/.android \
	$(if $(CA_BUNDLE),-v "$(CA_BUNDLE)":/certs/ca.pem:ro -e SSL_CERT_FILE=/certs/ca.pem -e GIT_SSL_CAINFO=/certs/ca.pem) \
	$(if $(GRADLE_KEYSTORE),-v "$(GRADLE_KEYSTORE)":/keystore/$(notdir $(GRADLE_KEYSTORE)):ro -e KEYSTORE=/keystore/$(notdir $(GRADLE_KEYSTORE))) \
	-e THEME -e THEME_FILE -e RES -e JAVA_SRC -e TARGET_SDK -e DEPENDENCIES -e MAVEN_REPOS -e GRADLE_EXTRA -e RESOURCES \
	-e INFO_PLIST -e AGP_VERSION -e DEBUGGABLE -e EXTRA_LIBS $(GRADLE_IMAGE)

$(GRADLE_CACHE):
	@mkdir -p $(dir $@)
	curl -fL --retry 3 -o $@.part $(GRADLE_URL)
	@echo "$(GRADLE_SHA256)  $@.part" | shasum -a 256 -c - || { rm -f $@.part; exit 1; }
	@mv $@.part $@

gradle-builder: $(GRADLE_CACHE) ## Build the Gradle packaging image on top of the build container (after make builder)
	docker build --build-arg BUILDER_IMAGE=$(BUILDER_IMAGE) --build-arg GRADLE_VERSION=$(GRADLE_VERSION) \
		-t $(GRADLE_IMAGE) -f Docker/Dockerfile.gradle Docker

gradle-container: container
	@docker image inspect $(GRADLE_IMAGE) >/dev/null 2>&1 || { echo "No $(GRADLE_IMAGE) image: run make gradle-builder"; exit 1; }
	@test -d "$(ANDROID_HOME)/platforms" || { echo "No Android SDK platforms in $(ANDROID_HOME): install one or set ANDROID_HOME"; exit 1; }
	@mkdir -p "$(HOME)/.android"

container:
	@docker info >/dev/null 2>&1 || { echo "Docker isn't running: start it (colima start)"; exit 1; }
	@docker image inspect $(BUILDER_IMAGE) >/dev/null 2>&1 || { echo "No $(BUILDER_IMAGE) image: run make builder"; exit 1; }
	@test -d "$(ANDROID_NDK)" || { echo "No NDK at $(ANDROID_NDK): install NDK r30 or set ANDROID_NDK"; exit 1; }

dock: container ## Run CMD="..." in the build container, or open a shell there without CMD
	@if [ -n "$$CMD" ]; then $(DOCKER) bash -c "$$CMD"; else $(DOCKER_IT) bash; fi

# --- API surface -----------------------------------------------------------------------------------

# The generator reads the iOS SDK's graphs (Xcode) of UIKit and of every framework module it writes stubs for, and,
# to know what Android already has, the Swift Android SDK's stdlib, Foundation and Dispatch graphs (extracted in the
# container). SwiftUI's API is spread over SwiftUI, SwiftUICore and CoreTransferable.
SYMBOLS_DIR    ?= build/symbols
IOS_MODULES    := UIKit UIUtilities
IOS_FRAMEWORKS := AdSupport AppTrackingTransparency UserNotificationsUI DeviceCheck EventKitUI ContactsUI \
	LinkPresentation DeveloperToolsSupport DeclaredAgeRange Compression MessageUI OSLog os SafariServices Messages \
	Symbols CoreTelephony PhotosUI UserNotifications AVKit WidgetKit Accessibility EventKit CoreLocation GLKit \
	CoreSpotlight Contacts Photos CryptoKit CoreImage MetricKit MapKit PassKit Security Combine WebKit CoreData \
	StoreKit Network Intents CoreText CoreMedia AppIntents SwiftUI SwiftUICore CoreTransferable AVFoundation \
	LocalAuthentication
# FoundationNetworking is read for the frameworks only: UIKit's stubs don't depend on it.
ANDROID_MODULES := Swift Foundation FoundationEssentials FoundationInternationalization Dispatch Android Observation \
	Synchronization FoundationNetworking

symbols: container ## Extract the iOS and Android symbol graphs into build/symbols, which make stubs reads (needs Xcode)
	@mkdir -p $(SYMBOLS_DIR)/ios $(SYMBOLS_DIR)/android
	@sdk=$$(xcrun --sdk iphoneos --show-sdk-path) && ver=$$(xcrun --sdk iphoneos --show-sdk-version) && \
	for m in $(IOS_MODULES) $(IOS_FRAMEWORKS); do \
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

stubs: ## Regenerate the API stubs of UIKit and the other frameworks from build/symbols (MODULES=A,B for some only; on the Mac)
	$(STUBGEN) $(if $(MODULES),--frameworks $(MODULES))

stub-values: ## Regenerate build/symbols/values.json and values/, the real values of the frameworks' constants (on the Mac)
	$(STUBGEN) --dump-values

ib-fixtures: ## Regenerate the Interface Builder test fixtures' Swift from Tools/IBCodegen/Fixtures
	$(IBCODEGEN) generate --output Tests/UIKitTests/InterfaceBuilder/Generated --module UIKitTests \
		--namespace IBFixtures --swift-sources Tests/UIKitTests/InterfaceBuilderTests.swift Tools/IBCodegen/Fixtures

objc-migrate: ## Rewrite an app's @objc, #selector and outlets for ObjectiveC: SOURCES=<paths> [MODE=android] [OUTPUT=<dir> [BASE=<dir>]] [ARGS="--dry-run --no-imports"]
	@test -n "$(SOURCES)" || { echo "Set SOURCES to the app's Swift files or folders"; exit 1; }
	$(OBJC_MIGRATE) --mode $(or $(MODE),shared) $(if $(OUTPUT),--output $(OUTPUT)) $(if $(BASE),--base $(BASE)) $(ARGS) $(SOURCES)

coverage: ## Show how much of UIKit's and the other frameworks' API is implemented, from build/stubgen-report.txt
	@test -f $(STUB_REPORT) || { echo "No $(STUB_REPORT): run make stubs"; exit 1; }
	@awk -F'[ ,]+' '/^types / { s = $$5; r = $$9; h = $$12; t = s + r + h; \
		printf "%s\n%d of %d members work (%.1f%%): %d hand-written, %d generated with real values; %d stubs trap.\n", \
		$$0, r + h, t, 100 * (r + h) / t, h, r, s } /^Skipped/ && !done { print; done = 1 }' $(STUB_REPORT)
	@awk '/^framework / { if (!n++) printf "\n%-24s %6s %12s %6s %6s %11s %7s %6s\n", "module", "iOS", "hand-written", \
		"real", "stubs", "unavailable", "skipped", "work"; t = $$6 + $$8 + $$10 + $$14; \
		printf "%-24s %6d %12d %6d %6d %11d %7d %5.1f%%\n", $$2, $$4, $$6, $$8, $$10, $$12, $$14, t ? 100 * ($$6 + $$8) / t : 0 }' $(STUB_REPORT)

# glslc comes from ANDROID_NDK when it has one, else the script picks the newest NDK in ANDROID_HOME.
GLSLC ?= $(firstword $(wildcard $(ANDROID_NDK)/shader-tools/*/glslc))

shaders: ## Compile Shaders/ to SPIR-V in Sources/VulkanRenderer/Shaders.swift (Scripts/compile-shaders.sh)
	ANDROID_HOME="$(ANDROID_HOME)" GLSLC="$(GLSLC)" bash Scripts/compile-shaders.sh

# --- Build and test (in the container) -------------------------------------------------------------

build: container ## Build the package for Linux (CONFIG=debug|release)
	$(DOCKER) $(SWIFT_BUILD) -c $(CONFIG) --scratch-path $(LINUX_SCRATCH)

build-android: container ## Build the package for Android (ANDROID_ARCH=aarch64|x86_64, CONFIG=debug|release)
	$(DOCKER) $(SWIFT_BUILD) -c $(CONFIG) --swift-sdk $(ANDROID_TRIPLE) --scratch-path $(ANDROID_SCRATCH)

# Suites run in parallel, but those that share UIKit's global state run one test at a time (SharedStateTests).
test: container ## Run the tests on Linux (FILTER=<suite or test> to pick some, SANITIZE=thread to find data races)
	$(DOCKER) swift test --build-system native --scratch-path $(if $(SANITIZE),.build/$(SANITIZE) --sanitize=$(SANITIZE),$(LINUX_SCRATCH)) $(if $(FILTER),--filter '$(FILTER)')

check-jni: ## Check that each Java method the Swift sources call through JNI exists with that signature (on the host; needs a JDK and the Android SDK)
	ANDROID_HOME="$(ANDROID_HOME)" python3 Scripts/check-jni.py

check-play-bridges: ## Compile the Play library bridges (Android/java-play) against their AARs and check the Swift calls to them (on the host; needs a JDK, the Android SDK and network)
	ANDROID_HOME="$(ANDROID_HOME)" python3 Scripts/check-play-bridges.py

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
VVL_ABI      := $(if $(filter x86_64,$(ANDROID_ARCH)),x86_64,arm64-v8a)
VVL_LIB      := Docker/cache/vvl-$(VVL_VERSION)$(ARCH_SUFFIX)/libVkLayer_khronos_validation.so

$(VVL_CACHE):
	@mkdir -p $(dir $@)
	curl -fL --retry 3 -o $@.part $(VVL_URL)
	@echo "$(VVL_SHA256)  $@.part" | shasum -a 256 -c - || { rm -f $@.part; exit 1; }
	@mv $@.part $@

$(VVL_LIB): $(VVL_CACHE)
	@mkdir -p $(dir $@)
	@lib=$$(tar -tzf $< | grep '/$(VVL_ABI)/libVkLayer_khronos_validation.so$$' | head -1) && test -n "$$lib" \
		&& tar -xzf $< -O "$$lib" > $@.part && mv $@.part $@ || { rm -f $@.part; echo "No $(VVL_ABI) layer in $<"; exit 1; }

example-android: container ## Build HelloUIKit (or EXAMPLE) for Android without packaging it (CONFIG=debug|release)
	$(DOCKER) $(SWIFT_BUILD) -c $(CONFIG) --swift-sdk $(ANDROID_TRIPLE) --package-path Examples/$(EXAMPLE) \
		--scratch-path $(HELLO_SCRATCH)

# PACKAGING=gradle packages with Gradle in the Gradle container (Scripts/package-gradle.sh), which also takes the
# app's Android libraries (DEPENDENCIES) and iOS resources (RESOURCES, INFO_PLIST). HelloUIKit's are in Examples.
PACKAGING    ?=
DEPENDENCIES ?=
RESOURCES    ?= $(if $(filter gradle,$(PACKAGING)),Examples/$(EXAMPLE)/Resources)
INFO_PLIST   ?= $(if $(filter gradle,$(PACKAGING)),Examples/$(EXAMPLE)/Resources/Info.plist)
export DEPENDENCIES RESOURCES INFO_PLIST RES JAVA_SRC TARGET_SDK MAVEN_REPOS GRADLE_EXTRA AGP_VERSION

ifeq ($(ANDROID_ARCH),x86_64)
ifeq ($(PACKAGING),gradle)
$(error Gradle packaging requires ANDROID_ARCH=aarch64)
endif
endif

APK_ASSETS := -
ifeq ($(EXAMPLE),EmulatorTests)
APK_ASSETS := Examples/EmulatorTests/Android/assets
ACTIVITY := com.soumyamahunt.emulatortests.TestActivity
export JAVA_SRC := Examples/EmulatorTests/Android/java
# run-as reads the test app's profile from private storage after the last interaction.
APK_COVERAGE := --enable-code-coverage -Xswiftc -DEMULATOR_COVERAGE
export DEBUGGABLE := 1
endif

apk: $(if $(filter gradle,$(PACKAGING)),gradle-container,container) $(FOUNDATION_LIB) $(if $(VALIDATION),$(VVL_LIB)) ## Build HelloUIKit (or EXAMPLE) and package it as build/HelloUIKit.apk (or build/EXAMPLE.apk) (CONFIG=release for speed; VALIDATION=1 adds Vulkan validation; THEME=material or THEME_FILE=mytheme.json picks its theme; PACKAGING=gradle packages with Gradle)
ifeq ($(PACKAGING),gradle)
	$(if $(GRADLE_KEYSTORE),@test -f "$(GRADLE_KEYSTORE)" || { echo "KEYSTORE: no file at $(GRADLE_KEYSTORE)" >&2; exit 1; })
	$(GRADLE_DOCKER) bash -c '$(if $(SWIFT_JAVA),HELLOUIKIT_SWIFT_JAVA=1) $(SWIFT_BUILD) -c $(CONFIG) --swift-sdk $(ANDROID_TRIPLE) --package-path Examples/$(EXAMPLE) \
		--scratch-path $(HELLO_SCRATCH) && bash Scripts/collect-libs.sh $(HELLO_BIN) $(APK_LIBS) strip && \
		$(if $(VALIDATION),EXTRA_LIBS="$$EXTRA_LIBS $(VVL_LIB)" DEBUGGABLE=1) bash Scripts/package-gradle.sh $(MANIFEST) $(APK_LIBS) - $(APK)'
else
	@bash Scripts/theme-asset.sh
	@mkdir -p "$(dir $(APK))" # The host signs the APK after Docker stages its libraries.
	$(DOCKER) bash -c '$(if $(SWIFT_JAVA),HELLOUIKIT_SWIFT_JAVA=1) $(SWIFT_BUILD) $(APK_COVERAGE) -c $(CONFIG) --swift-sdk $(ANDROID_TRIPLE) --package-path Examples/$(EXAMPLE) \
		--scratch-path $(HELLO_SCRATCH) && ANDROID_ARCH=$(ANDROID_ARCH) bash Scripts/collect-libs.sh $(HELLO_BIN) $(APK_LIBS) strip'
	ANDROID_HOME="$(ANDROID_HOME)" ANDROID_ARCH=$(ANDROID_ARCH) $(if $(VALIDATION),EXTRA_LIBS="$(VVL_LIB)" DEBUGGABLE=1) \
		bash Scripts/package-apk.sh $(MANIFEST) $(APK_LIBS) $(APK_ASSETS) $(APK)
endif

test-tools: container ## Run the tests of Tools/BundlePacker, which packs iOS resources for PACKAGING=gradle
	$(DOCKER) swift test --package-path Tools/BundlePacker --scratch-path .build/bundlepacker

emulator: ## Start the Android emulator (AVD=...) in the background and wait for it to boot
	@mkdir -p build
	nohup "$(ANDROID_HOME)/emulator/emulator" -avd "$(AVD)" >build/emulator.log 2>&1 &
	$(ADB) wait-for-device shell 'while [ "$$(getprop sys.boot_completed)" != 1 ]; do sleep 1; done'

install: apk ## Build the APK and install it on DEVICE
	$(ADB) install -r $(APK)

run: install ## Build, install and launch HelloUIKit (or EXAMPLE) on DEVICE
	$(ADB) shell am start -S -n $(APP_ID)/$(ACTIVITY)

stop: ## Quit HelloUIKit (or EXAMPLE) on DEVICE
	-$(ADB) shell am force-stop $(APP_ID)

logs: ## Stream UIKit's and the Swift runtime's logs, and crashes, from DEVICE
	$(ADB) logcat -v time -s UIKit SwiftRuntime AndroidRuntime DEBUG libc

screenshot: ## Save DEVICE's screen to build/screenshot.png
	@mkdir -p build
	$(ADB) exec-out screencap -p > build/screenshot.png
	@echo "Wrote build/screenshot.png"

.PHONY: lint-tests api-tests api-tests-build api-tests-run api-tests-index e2e e2e-run e2e-coverage e2e-environments \
	ios-parity api-breakage bench fuzz smoke-run
lint-tests: ## Flag test changes that weaken the tests or chase coverage (BASE=<ref>, default: the merge base with origin/main)
	python3 Scripts/lint-tests.py $(if $(BASE),--base $(BASE))

e2e-coverage: ## Merge package and activity profiles after running api-tests and e2e on the same build
	ANDROID_NDK="$(ANDROID_NDK)" bash Scripts/report-device-coverage.sh "$(API_DIR)" build/device-coverage build/emulator-tests/activity.profraw build/emulator-tests/recovery.profraw

api-tests: api-tests-build ## Cross-compile the package tests and run them on DEVICE
	$(MAKE) api-tests-run

# What the container writes in the repository belongs to root with Docker on Linux (colima maps it to the Mac's
# user): hand it back, so the host steps that follow can write next to it and delete it.
HOST_IDS     := $(shell id -u):$(shell id -g)

api-tests-build: container $(FOUNDATION_LIB) ## Build the Android test executable and collect its runtime libraries
	@mkdir -p "$(dir $(API_DIR))"
	$(DOCKER) bash -c 'LLVM_PROFILE_FILE=/tmp/host-%p.profraw ANDROIDKIT_DEVICE_TESTS=1 $(SWIFT_BUILD) \
		--swift-sdk $(ANDROID_TRIPLE) --scratch-path $(API_SCRATCH) --build-tests --enable-code-coverage \
		-Xswiftc -DANDROIDKIT_COVERAGE && \
		ANDROID_ARCH=$(ANDROID_ARCH) bash Scripts/collect-libs.sh $(API_BIN) $(API_DIR) strip && \
		mv $(API_DIR)/libmain.so $(API_DIR)/AndroidKitPackageTests.xctest && chown -R $(HOST_IDS) $(API_DIR)'
	$(MAKE) api-tests-index

api-tests-index: container ## Index public Swift declarations in the previously built Android modules
	@set -eu; mkdir -p build; graphs=$$(mktemp -d build/api-graphs.XXXXXXXX); \
		trap 'rm -rf "$$graphs"' EXIT; \
		python3 Scripts/device-api.py commands "$(API_DEBUG)" "$$graphs" > "$$graphs/extract.sh"; \
		$(DOCKER) bash -c "bash '$$graphs/extract.sh' && chown -R $(HOST_IDS) '$$graphs'"; \
		python3 Scripts/device-api.py index "$$graphs" "$(API_DIR)/public-api.json.gz"

api-tests-run: ## Run the previously built package tests on DEVICE and report coverage
	ANDROID_HOME="$(ANDROID_HOME)" ANDROID_NDK="$(ANDROID_NDK)" bash Scripts/run-device-tests.sh "$(DEVICE)" "$(API_DIR)"

e2e: ## Build and run the on-device checks and snapshots on DEVICE (RECORD=1 updates baselines)
	$(MAKE) apk EXAMPLE=EmulatorTests CONFIG=debug
	$(MAKE) e2e-run

e2e-run: ## Install and test an already built EmulatorTests APK (NO_SNAPSHOTS=1 saves the screens without comparing them)
	java -Djava.awt.headless=true $(if $(VALIDATION),-Dandroidkit.validation=true) Scripts/EmulatorTests.java "$(ANDROID_HOME)/platform-tools/adb" "$(DEVICE)" $(if $(filter 1,$(RECORD)),--record) $(if $(filter 1,$(NO_SNAPSHOTS)),--no-snapshots)

e2e-environments: ## Check an already built EmulatorTests APK under a right-to-left language, dark mode and the largest text (API 33+)
	java -Djava.awt.headless=true Scripts/EmulatorTests.java "$(ANDROID_HOME)/platform-tools/adb" "$(DEVICE)" --environments

# --- Other checks ----------------------------------------------------------------------------------

ios-parity: ## Compare Tests/UIKitTests/Parity's values with what the iOS simulator gives (RECORD=1 rewrites them; SIMULATOR=<udid>; on the Mac)
	bash Scripts/record-ios-parity.sh $(if $(filter 1,$(RECORD)),,--check) $(SIMULATOR)

API_BASE ?= origin/main
api-breakage: container ## List the public API changes since API_BASE (default origin/main) that would break an app
	$(DOCKER) bash -c 'git config --global --add safe.directory /src && swift package diagnose-api-breaking-changes "$(API_BASE)" --build-system native --scratch-path .build/api-breakage'

bench: container ## Run the Linux benchmarks and compare them with Tests/Benchmarks/baselines.json (RECORD=1 rewrites it)
	docker run $(DOCKER_ARGS) -e ANDROIDKIT_BENCHMARKS=1 $(if $(filter 1,$(RECORD)),-e ANDROIDKIT_BENCHMARKS_RECORD=1) $(BUILDER_IMAGE) \
		swift test -c release -Xswiftc -enable-testing --build-system native --scratch-path .build/linux-release --filter Benchmarks

FUZZ_SECONDS ?= 60
fuzz: container ## Run each libFuzzer target in Fuzz/ for FUZZ_SECONDS (default 60), keeping crashes in build/fuzz
	$(DOCKER) bash Scripts/run-fuzzers.sh "$(FUZZ_SECONDS)"

smoke-run: ## Install a release build of FrameworksDemo (build/FrameworksDemo.apk) on DEVICE, launch it and check it keeps running
	ANDROID_HOME="$(ANDROID_HOME)" bash Scripts/smoke-launch.sh "$(DEVICE)" build/FrameworksDemo.apk com.soumyamahunt.frameworksdemo

# --- Cleanup ---------------------------------------------------------------------------------------

clean: ## Remove build products (.build, build/apk, the APK); keeps build/symbols and build/fonts
	rm -rf .build build/apk $(APK)

reset: clean ## Also remove the stub generator's build and the build container image (make builder remakes it)
	rm -rf Tools/UIKitStubGen/.build Examples/$(EXAMPLE)/.build .swiftpm
	-docker image rm $(BUILDER_IMAGE)
