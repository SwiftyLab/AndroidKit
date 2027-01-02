import Foundation

/// The text of the files AppSetup writes into the app's `Android/` folder.
public struct Templates {
    public var plan: AppPlan
    /// AndroidKit's folder, as the Makefile's default and Package.swift's fallback give it.
    public var androidKitPath: String
    /// The repository's folder name, for the Makefile's cache folder.
    public var repositoryName: String

    public init(plan: AppPlan, androidKitPath: String, repositoryName: String) {
        self.plan = plan
        self.androidKitPath = androidKitPath
        self.repositoryName = repositoryName
    }

    static let header = "Written by AndroidKit's app setup (Scripts/setup-app.sh), and yours to edit:\n"
        + "running the setup again keeps it, unless it's given --force."

    /// `Sources/<Module>/<link>` → the folder of the migrated copy it points at, for each module.
    public func links(_ module: AppPlan.Module) -> [(name: String, folder: String)] {
        var used: Set<String> = []
        return module.folders.map { folder in
            var name = module.folders.count == 1 ? "Source" : ((folder as NSString).lastPathComponent.isEmpty ? "Source" : (folder as NSString).lastPathComponent)
            var n = 2
            let base = name
            while !used.insert(name).inserted { name = "\(base)\(n)"; n += 1 }
            return (name, folder)
        }
    }

    public var gitignore: String {
        """
        .generated/
        .build/
        Sources/*/Generated/
        Package.resolved
        local.mk

        """
    }

    public var packageSwift: String {
        var lines: [String] = []
        lines.append("// swift-tools-version: 6.0")
        lines.append("// The Android build of \(plan.app.xcodeTarget).")
        lines.append("// " + Self.header.replacingOccurrences(of: "\n", with: "\n// "))
        lines.append("// Each target builds one of the iOS app's modules from its copy migrated for Android (`make generate`):")
        lines.append("// Sources/<Module>/Source links to .generated/objc/<folder>. The iOS sources stay where Xcode has them.")
        lines.append("import PackageDescription")
        lines.append("")
        lines.append("// Where AndroidKit is. The Makefile sets ANDROIDKIT (local.mk can change it for this machine).")
        lines.append("let androidKit = Context.environment[\"ANDROIDKIT\"] ?? \(quote(androidKitPath))")
        lines.append("let android: TargetDependencyCondition? = .when(platforms: [.android])")
        lines.append("")
        lines.append("/// Imported into every file, as the iOS build gets them through Objective-C interop and the SDK. objc-migrate")
        lines.append("/// runs with --no-imports to match (migrate.sh).")
        lines.append("let importedModules = [\"ObjectiveC\"]")
        lines.append("let importFlags: SwiftSetting = .unsafeFlags(")
        lines.append("    importedModules.flatMap { [\"-Xfrontend\", \"-import-module\", \"-Xfrontend\", $0] }, .when(platforms: [.android]))")
        lines.append("")
        lines.append("func product(_ name: String) -> Target.Dependency {")
        lines.append("    .product(name: name, package: \"AndroidKit\", condition: android)")
        lines.append("}")
        if !plan.standIns.isEmpty {
            lines.append("func standIn(_ name: String) -> Target.Dependency {")
            lines.append("    .product(name: name, package: \"StandIns\", condition: android)")
            lines.append("}")
        }
        lines.append("")
        lines.append("let package = Package(")
        lines.append("    name: \(quote(plan.packageName)),")
        lines.append("    dependencies: [")
        lines.append("        .package(name: \"AndroidKit\", path: androidKit),")
        if !plan.standIns.isEmpty {
            lines.append("        // Modules the app imports that don't build for Android (third-party SDKs): see StandIns/Package.swift.")
            lines.append("        .package(name: \"StandIns\", path: \"StandIns\"),")
        }
        for p in plan.packages {
            if p.commentedOut {
                lines.append("        // The Xcode project's package \(p.identity): try it, or replace it with a stand-in (its products are stand-ins for now).")
                lines.append("        // .package(\(p.declaration)),")
            } else {
                lines.append("        .package(\(p.declaration)),")
            }
        }
        lines.append("    ],")
        lines.append("    targets: [")
        for m in plan.modules {
            var deps: [String] = m.dependencies.map(quote)
            deps += m.products.map { "product(\(quote($0)))" }
            deps += m.standIns.map { "standIn(\(quote($0)))" }
            deps += m.packageProducts.map { ".product(name: \(quote($0.product)), package: \(quote($0.package)))" }
            var settings = ["importFlags", ".swiftLanguageMode(.v\(m.languageMode))"]
            settings += m.conditions.map { ".define(\(quote($0)))" }
            settings += m.debugConditions.map { ".define(\(quote($0)), .when(configuration: .debug))" }
            let links = self.links(m)
            let excludes: [String] = m.scan.otherSwiftFiles.compactMap { file in
                for l in links where file.hasPrefix(l.folder + "/") || l.folder.isEmpty {
                    return l.name + "/" + (l.folder.isEmpty ? file : String(file.dropFirst(l.folder.count + 1)))
                }
                return nil
            }
            if m.isApp {
                lines.append("        // The app: Android's NativeActivity loads it as libmain.so and calls the `main` that @main writes.")
                lines.append("        .executableTarget(")
            } else {
                lines.append("        .target(")
            }
            lines.append("            name: \(quote(m.name)),")
            lines.append("            dependencies: [\(deps.joined(separator: ", "))],")
            lines.append("            path: \(quote("Sources/" + m.name)),")
            if !excludes.isEmpty {
                lines.append("            // Swift files in the folder that the Xcode target doesn't build.")
                lines.append("            exclude: [")
                for e in excludes { lines.append("                \(quote(e)),") }
                lines.append("            ],")
            }
            lines.append("            swiftSettings: [\(settings.joined(separator: ", "))]" + (m.isApp ? "," : ""))
            if m.isApp {
                lines.append("            linkerSettings: [.unsafeFlags([\"-Xclang-linker\", \"-shared\"], .when(platforms: [.android]))]")
            }
            lines.append("        ),")
        }
        lines.append("    ]")
        lines.append(")")
        return lines.joined(separator: "\n") + "\n"
    }

    public var standInsPackage: String {
        var lines = ["// swift-tools-version: 6.0",
                     "// Stand-ins for the modules the app imports that don't build for Android, one library each. Each declares",
                     "// the part of the module's API the app uses, so the app's `import` and calls compile unchanged. See the",
                     "// porting skill's references/third-party-sdks.md: an Android SDK behind the iOS API, pure Swift, or a no-op.",
                     "// " + Self.header.replacingOccurrences(of: "\n", with: "\n// "),
                     "import PackageDescription",
                     "",
                     "let androidKit = Context.environment[\"ANDROIDKIT\"] ?? \(quote(androidKitPath.hasPrefix("/") ? androidKitPath : "../" + androidKitPath))",
                     "",
                     "let package = Package(",
                     "    name: \"StandIns\",",
                     "    products: ["]
        for s in plan.standIns { lines.append("        .library(name: \(quote(s)), targets: [\(quote(s))]),") }
        lines.append("    ],")
        lines.append("    dependencies: [.package(name: \"AndroidKit\", path: androidKit)],")
        lines.append("    targets: [")
        for s in plan.standIns {
            lines.append("        .target(name: \(quote(s)), dependencies: [.product(name: \"UIKit\", package: \"AndroidKit\"), .product(name: \"OSLog\", package: \"AndroidKit\")], swiftSettings: [.swiftLanguageMode(.v5)]),")
        }
        lines.append("    ]")
        lines.append(")")
        return lines.joined(separator: "\n") + "\n"
    }

    public func standInSource(_ name: String) -> String {
        let users = plan.modules.filter { $0.standIns.contains(name) }.map(\.name)
        return """
        // A stand-in for \(name) on Android, which the app's \(users.joined(separator: ", ")) import\(users.count == 1 ? "s" : ""). Declare here the part of
        // its API the app uses, written from its public interface and documentation: the porting skill's
        // references/third-party-sdks.md says how. Until then, the files that use it don't compile for Android.
        import Foundation
        import OSLog

        """
    }

    public var migrateScript: String {
        let folders = plan.modules.flatMap(\.folders).filter { !$0.isEmpty }
        return """
        #!/usr/bin/env bash
        # \(Self.header.replacingOccurrences(of: "\n", with: "\n# "))
        # Writes .generated/objc: the modules' Swift migrated for Android. Incremental: with nothing changed it only checks
        # hashes. Runs in AndroidKit's build container (make migrate).
        set -euo pipefail
        here=$(cd "$(dirname "$0")" && pwd)
        repo=$(dirname "$here")
        androidkit=${ANDROIDKIT:?set ANDROIDKIT to AndroidKit\\'s folder}
        tools=${TOOLS:-$HOME/.cache/androidkit-tools}

        # Every module's folder, in one run: a #selector in one module can make a class in another a selector target.
        folders=(\(folders.map(shellQuote).joined(separator: " ")))

        migrate=$tools/objc-migrate/release/objc-migrate
        if [ ! -x "$migrate" ] || [ -n "$(find "$androidkit/Tools/ObjCMigrate/Sources" "$androidkit/Tools/IBCodegen/Sources" \\
            -newer "$migrate" -name '*.swift' | head -1)" ]; then
          swift build -c release --package-path "$androidkit/Tools/ObjCMigrate" --scratch-path "$tools/objc-migrate" \\
            --product objc-migrate
        fi

        mkdir -p "$here/.generated"
        cd "$repo"
        "$migrate" --mode android --no-imports --output "$here/.generated/objc" --base "$repo" "${folders[@]}" \\
          2>"$here/.generated/objc-migrate.log" || { tail -20 "$here/.generated/objc-migrate.log" >&2; exit 1; }
        tail -1 "$here/.generated/objc-migrate.log"

        """
    }

    public var generateScript: String {
        var ib: [String] = []
        let withDocuments = plan.modules.filter { $0.scan.interfaceBuilderDocuments > 0 }
        for m in withDocuments {
            var args = ["ib", shellQuote(m.name)]
            for other in plan.modules {
                for folder in other.folders {
                    let source = "$here/.generated/objc" + (folder.isEmpty ? "" : "/" + folder)
                    args.append(other.name == m.name ? "--swift-sources \"\(source)\"" : "--swift-sources \(other.name)=\"\(source)\"")
                }
            }
            args += m.folders.map { "\"$repo\(($0.isEmpty ? "" : "/" + $0))\"" }
            ib.append(args.joined(separator: " "))
        }
        let app = plan.app
        var register: [String] = []
        if !withDocuments.isEmpty {
            register.append("# One call for the app to make at launch, under #if os(Android): AndroidInterfaceBuilder.registerAll().")
            register.append("mkdir -p \"$here/Sources/\(app.name)/Generated/InterfaceBuilder\"")
            register.append("{")
            register.append("  echo '// Generated by generate.sh. Do not edit.'")
            register.append("  echo '#if os(Android)'")
            for m in withDocuments where !m.isApp { register.append("  echo 'import \(m.name)'") }
            register.append("  echo '/// Registers every module'\\''s storyboards and xibs, so UINib and UIStoryboard find them.'")
            register.append("  echo '@MainActor enum AndroidInterfaceBuilder {'")
            register.append("  echo '    static func registerAll() {'")
            for m in withDocuments {
                register.append(m.isApp ? "  echo '        _\(m.name)InterfaceBuilderFiles.registerAll()'"
                                        : "  echo '        _\(m.name)InterfaceBuilderRegistration.registerAll()'")
            }
            register.append("  echo '    }'")
            register.append("  echo '}'")
            register.append("  echo '#endif'")
            register.append("} >\"$here/Sources/\(app.name)/Generated/InterfaceBuilder/AndroidInterfaceBuilder.swift\"")
        }
        var info: [String] = []
        if plan.generatedInfoPlist != nil {
            info.append("# Xcode generates the app's Info.plist from build settings: Info.plist here is the setup's copy of it.")
            info.append("cp \"$here/Info.plist\" \"$here/.generated/Info.plist\"")
        } else if let plist = plan.infoPlist {
            info.append("# The app's Info.plist, with the build settings it refers to that packaging doesn't fill in.")
            var sed = ["sed"]
            for (name, value) in plan.infoPlistSettings {
                let escaped = value.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "|", with: "\\|")
                    .replacingOccurrences(of: "&", with: "\\&")
                sed.append("-e " + shellQuote("s|$(\(name))|\(escaped)|g; s|${\(name)}|\(escaped)|g"))
            }
            if sed.count == 1 { sed = ["cat"] }
            info.append("\(sed.joined(separator: " ")) \"$repo/\(plist)\" >\"$here/.generated/Info.plist\"")
        } else {
            info.append("# The app has no Info.plist: an empty one, which packaging fills in from the manifest.")
            info.append("printf '%s\\n' '<?xml version=\"1.0\" encoding=\"UTF-8\"?>' '<plist version=\"1.0\"><dict/></plist>' >\"$here/.generated/Info.plist\"")
        }
        return """
        #!/usr/bin/env bash
        # \(Self.header.replacingOccurrences(of: "\n", with: "\n# "))
        # Fills .generated: the migrated Swift (migrate.sh), the Swift that IBCodegen compiles the storyboards and xibs to,
        # and the app's Info.plist for packaging. Runs in AndroidKit's build container (make generate).
        set -euo pipefail
        here=$(cd "$(dirname "$0")" && pwd)
        repo=$(dirname "$here")
        androidkit=${ANDROIDKIT:?set ANDROIDKIT to AndroidKit\\'s folder}
        tools=${TOOLS:-$HOME/.cache/androidkit-tools}

        bash "$here/migrate.sh"

        ibcodegen=$tools/ibcodegen/release/ibcodegen
        build_ibcodegen() {
          if [ ! -x "$ibcodegen" ] || [ -n "$(find "$androidkit/Tools/IBCodegen/Sources" -newer "$ibcodegen" -name '*.swift' | head -1)" ]; then
            swift build -c release --package-path "$androidkit/Tools/IBCodegen" --scratch-path "$tools/ibcodegen" --product ibcodegen
          fi
        }

        # ib <module> <ibcodegen options and the module's folders>: compiles the module's storyboards and xibs into
        # Sources/<module>/Generated/InterfaceBuilder, and writes a public way for the app to register them.
        ib() {
          local module=$1; shift
          local out=$here/Sources/$module/Generated/InterfaceBuilder
          build_ibcodegen
          rm -rf "$out"
          mkdir -p "$out"
          "$ibcodegen" generate --output "$out" --module "$module" --namespace "_${module}InterfaceBuilderFiles" \\
            --framework-sources UIKit="$androidkit/Sources/UIKit" "$@"
          cat >"$out/_${module}InterfaceBuilderRegistration.swift" <<SWIFT
        // Generated by generate.sh. Do not edit.
        #if os(Android)
        public enum _${module}InterfaceBuilderRegistration {
            @MainActor public static func registerAll() { _${module}InterfaceBuilderFiles.registerAll() }
        }
        #endif
        SWIFT
        }

        \((ib.isEmpty ? ["# No module has storyboards or xibs."] : ib).joined(separator: "\n"))

        \((register.isEmpty ? ["# Nothing to register."] : register).joined(separator: "\n"))

        \(info.joined(separator: "\n"))

        """
    }

    public var manifest: String {
        var lines: [String] = []
        lines.append("<?xml version=\"1.0\" encoding=\"utf-8\"?>")
        // XML comments can't hold "--".
        lines.append("<!-- \(Self.header.replacingOccurrences(of: "--force", with: "its force option").replacingOccurrences(of: "\n", with: "\n     "))")
        lines.append("     AndroidKit's activity loads the app's libmain.so and runs its @main. Its Java classes need hasCode=\"true\". -->")
        lines.append("<manifest xmlns:android=\"http://schemas.android.com/apk/res/android\"")
        lines.append("    package=\(attr(plan.applicationID))")
        lines.append("    android:versionCode=\(attr(plan.versionCode))")
        lines.append("    android:versionName=\(attr(plan.versionName))>")
        var lastReason = ""
        for p in plan.permissions {
            if p.reason != lastReason { lines.append("    <!-- \(xml(p.reason)) -->"); lastReason = p.reason }
            lines.append("    <uses-permission android:name=\(attr(p.name))" + (p.maxSdk.map { " android:maxSdkVersion=\"\($0)\"" } ?? "") + " />")
        }
        if plan.permissions.contains(where: { $0.name == "android.permission.CAMERA" }) {
            lines.append("    <uses-feature android:name=\"android.hardware.camera\" android:required=\"false\" />")
        }
        lines.append("    <!-- What UIApplication.canOpenURL may ask about (LSApplicationQueriesSchemes), and the services AndroidKit looks for. -->")
        lines.append("    <queries>")
        for (action, reason) in plan.queryActions {
            lines.append("        <!-- \(xml(reason)) -->")
            lines.append("        <intent>")
            lines.append("            <action android:name=\(attr(action)) />")
            lines.append("        </intent>")
        }
        var queries: [(String, String)] = [("android.intent.action.VIEW", "https"), ("android.intent.action.SENDTO", "mailto"),
                                           ("android.intent.action.DIAL", "tel")]
        for scheme in plan.queriedSchemes where !queries.contains(where: { $0.1 == scheme }) {
            queries.append(("android.intent.action.VIEW", scheme))
        }
        for (action, scheme) in queries {
            lines.append("        <intent>")
            lines.append("            <action android:name=\(attr(action)) />")
            lines.append("            <data android:scheme=\(attr(scheme)) />")
            lines.append("        </intent>")
        }
        lines.append("    </queries>")
        lines.append("    <application")
        lines.append("        android:label=\(attr(plan.label))")
        lines.append("        android:hasCode=\"true\"")
        lines.append("        android:extractNativeLibs=\"false\"")
        lines.append("        android:theme=\"@style/Theme.UIKit\">")
        lines.append("        <activity")
        lines.append("            android:name=\"com.soumyamahunt.androidkit.UIKitActivity\"")
        lines.append("            android:exported=\"true\"")
        lines.append("            android:launchMode=\"singleTask\"")
        lines.append("            android:configChanges=\"orientation|screenSize|screenLayout|smallestScreenSize|keyboardHidden|keyboard|density|uiMode|navigation|fontScale|fontWeightAdjustment|assetsPaths\"")
        lines.append("            android:windowSoftInputMode=\"adjustResize\">")
        lines.append("            <meta-data android:name=\"android.app.lib_name\" android:value=\"main\" />")
        lines.append("            <intent-filter>")
        lines.append("                <action android:name=\"android.intent.action.MAIN\" />")
        lines.append("                <category android:name=\"android.intent.category.LAUNCHER\" />")
        lines.append("            </intent-filter>")
        if !plan.urlSchemes.isEmpty {
            lines.append("            <!-- The app's URL schemes (CFBundleURLTypes) open it. -->")
            lines.append("            <intent-filter>")
            lines.append("                <action android:name=\"android.intent.action.VIEW\" />")
            lines.append("                <category android:name=\"android.intent.category.DEFAULT\" />")
            lines.append("                <category android:name=\"android.intent.category.BROWSABLE\" />")
            for s in plan.urlSchemes { lines.append("                <data android:scheme=\(attr(s)) />") }
            lines.append("            </intent-filter>")
        }
        lines.append("        </activity>")
        lines.append("        <!-- Hands the app's files to other apps as content:// URLs. The authority is the package name plus \".uikit.files\". -->")
        lines.append("        <provider")
        lines.append("            android:name=\"com.soumyamahunt.androidkit.UIKitFileProvider\"")
        lines.append("            android:authorities=\(attr(plan.applicationID + ".uikit.files"))")
        lines.append("            android:exported=\"false\"")
        lines.append("            android:grantUriPermissions=\"true\" />")
        lines.append("        <!-- Fires scheduled local notifications. -->")
        lines.append("        <receiver")
        lines.append("            android:name=\"com.soumyamahunt.androidkit.UIKitNotificationReceiver\"")
        lines.append("            android:exported=\"false\" />")
        lines.append("    </application>")
        lines.append("</manifest>")
        return lines.joined(separator: "\n") + "\n"
    }

    public var dependencies: String? {
        guard !plan.playLibraries.isEmpty else { return nil }
        var lines = ["# The app's Android libraries, one `group:name:version` a line (AndroidKit's docs/uikit/packaging.md).",
                     "# Google's libraries below turn on AndroidKit's bridges to them, for what the iOS code uses.",
                     "# " + Self.header.replacingOccurrences(of: "\n", with: "\n# ")]
        for (library, reason) in plan.playLibraries {
            lines.append("#")
            lines.append("# For \(reason):")
            lines += library.comment.map { "# " + $0 }
            lines += library.coordinates
        }
        return lines.joined(separator: "\n") + "\n"
    }

    public var makefile: String {
        let app = plan.app.name
        let resources = Array(Set(plan.modules.flatMap(\.folders))).sorted().map { $0.isEmpty ? "$(REPO)" : "$(REPO)/\($0)" }
        let cache = repositoryName.lowercased().filter { $0.isLetter || $0.isNumber || $0 == "-" }
        return """
        # \(Self.header.replacingOccurrences(of: "\n", with: "\n# "))
        # make generate | build | apk | install | run | stop | logs | screenshot. Everything builds in AndroidKit's containers.
        -include local.mk                # ANDROIDKIT, CA_BUNDLE, DEVICE: per machine, git-ignored

        ANDROIDKIT   ?= $(abspath \(androidKitPath))
        SCRATCH      ?= $(HOME)/.cache/\(cache.isEmpty ? "app" : cache)-android
        CONFIG       ?= debug
        THEME        ?= material
        J            ?= 4
        TARGET       ?=
        ANDROID_HOME ?= $(HOME)/Library/Android/sdk
        ANDROID_NDK  ?= $(ANDROID_HOME)/ndk/30.0.16248370
        DEVICE       ?= emulator-5554
        ADB           = "$(ANDROID_HOME)/platform-tools/adb" -s $(DEVICE)
        APP_ID       := \(plan.applicationID)
        TRIPLE       := aarch64-unknown-linux-android30
        BIN          := $(SCRATCH)/main/$(TRIPLE)/$(CONFIG)/\(app)
        APK          := $(SCRATCH)/\(app).apk
        SWIFT_BUILD   = swift build --build-system native -c $(CONFIG) --swift-sdk $(TRIPLE) -j $(J) --scratch-path $(SCRATCH)/main
        REPO         := $(abspath ..)
        # The app's resources: BundlePacker takes the .lproj folders, asset catalogs and other files from its modules' folders.
        RESOURCE_DIRS = \(resources.joined(separator: " "))

        # The repository's parent, and AndroidKit, are mounted at the same paths, so paths work the same in the container.
        ROOT         := $(abspath ../..)
        DOCKER_ARGS   = --rm -e ANDROIDKIT_OPTIMIZE_DEBUG=1 -e ANDROIDKIT=$(ANDROIDKIT) -e TOOLS=$(SCRATCH)/tools \\
        \t-v "$(ANDROID_NDK)":/ndk:ro -v "$(ROOT)":"$(ROOT)" -v "$(ANDROIDKIT)":"$(ANDROIDKIT)" -v "$(SCRATCH)":"$(SCRATCH)" -w "$(CURDIR)" \\
        \t$(if $(CA_BUNDLE),-v "$(CA_BUNDLE)":/certs/ca.pem:ro -e SSL_CERT_FILE=/certs/ca.pem -e GIT_SSL_CAINFO=/certs/ca.pem)
        DOCKER        = docker run $(DOCKER_ARGS) androidkit-builder:6.4.3
        GRADLE_DOCKER = docker run $(DOCKER_ARGS) -v "$(ANDROID_HOME)":/android-sdk:ro -v "$(HOME)/.android":/root/.android \\
        \t-e RESOURCES -e INFO_PLIST -e DEBUGGABLE -e THEME -e DEPENDENCIES androidkit-gradle:6.4.3

        .PHONY: migrate generate build apk install run stop logs screenshot

        $(SCRATCH): ; @mkdir -p "$@"

        migrate: | $(SCRATCH)
        \t$(DOCKER) bash migrate.sh

        generate: | $(SCRATCH)
        \t$(DOCKER) bash generate.sh

        build: | $(SCRATCH)
        \t$(DOCKER) bash -c 'bash generate.sh && $(SWIFT_BUILD) $(if $(TARGET),--target $(TARGET))'

        apk: export RESOURCES = $(RESOURCE_DIRS)
        apk: export INFO_PLIST = $(CURDIR)/.generated/Info.plist
        apk: export DEBUGGABLE = 1
        apk: export THEME := $(THEME)
        apk: export DEPENDENCIES = \(dependencies == nil ? "" : "$(CURDIR)/dependencies.txt")
        apk: | $(SCRATCH)
        \t$(MAKE) -C "$(ANDROIDKIT)" foundation ANDROID_NDK="$(ANDROID_NDK)"
        \t$(GRADLE_DOCKER) bash -c 'bash generate.sh && $(SWIFT_BUILD) --product \(app) && \\
        \t\tbash "$(ANDROIDKIT)/Scripts/collect-libs.sh" "$(BIN)" "$(SCRATCH)/libs" strip && \\
        \t\tbash "$(ANDROIDKIT)/Scripts/package-gradle.sh" AndroidManifest.xml "$(SCRATCH)/libs" - "$(APK)"'

        install: apk ; $(ADB) install -r "$(APK)"
        run: install ; $(ADB) shell am start -S -n $(APP_ID)/com.soumyamahunt.androidkit.UIKitActivity
        stop: ; -$(ADB) shell am force-stop $(APP_ID)
        logs: ; $(ADB) logcat -v time -s UIKit SwiftRuntime AndroidRuntime DEBUG libc
        screenshot: | $(SCRATCH)
        \t$(ADB) exec-out screencap -p > "$(SCRATCH)/screenshot.png"

        """
    }

    public var generatedInfoPlist: Data? {
        guard let plist = plan.generatedInfoPlist else { return nil }
        return try? PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
    }

    // MARK: Quoting

    func quote(_ s: String) -> String {
        "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }
    func shellQuote(_ s: String) -> String {
        s.allSatisfy { $0.isLetter || $0.isNumber || "-_./".contains($0) } ? s : "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
    func xml(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }
    func attr(_ s: String) -> String { "\"" + xml(s) + "\"" }
}
