// AndroidKit's Gradle packaging: one application module that packages the app's Swift libraries (lib/arm64-v8a),
// AndroidKit's Java bridges and the app's own Java, the resources and assets, and the Maven and AAR libraries the app
// declares (DEPENDENCIES). Scripts/package-gradle.sh runs it in the Gradle container; see
// docs/uikit/packaging.md, "Packaging with Gradle". Nothing is shrunk or obfuscated, so the bridges' native method
// names stay as they are.
plugins {
    id("com.android.application")
}

fun setting(name: String): String? = providers.gradleProperty("androidkit.$name").orNull?.takeIf { it.isNotEmpty() }
fun required(name: String): String = setting(name) ?: throw GradleException("Set -Pandroidkit.$name")
fun folders(name: String): List<String> = setting(name)?.split(File.pathSeparator)?.filter { it.isNotEmpty() } ?: emptyList()

android {
    namespace = required("namespace")
    compileSdk = required("compileSdk").toInt()
    setting("buildTools")?.let { buildToolsVersion = it }

    defaultConfig {
        applicationId = required("applicationId")
        minSdk = 30
        targetSdk = required("targetSdk").toInt()
        setting("versionCode")?.let { versionCode = it.toInt() }
        setting("versionName")?.let { versionName = it }
        // AndroidKit builds for arm64 only: leave out other ABIs' libraries that AARs bring.
        ndk { abiFilters += "arm64-v8a" }
    }

    signingConfigs {
        create("androidkit") {
            storeFile = file(required("keystore"))
            storePassword = setting("storePassword") ?: "android"
            keyAlias = setting("keyAlias") ?: "androiddebugkey"
            keyPassword = setting("keyPassword") ?: "android"
        }
    }

    buildTypes {
        getByName("debug") {
            signingConfig = signingConfigs.getByName("androidkit")
        }
        getByName("release") {
            isMinifyEnabled = false
            signingConfig = signingConfigs.getByName("androidkit")
        }
    }

    sourceSets.getByName("main") {
        manifest.srcFile(required("manifest"))
        java.setSrcDirs(folders("javaDirs"))
        res.setSrcDirs(folders("resDirs"))
        assets.setSrcDirs(folders("assetDirs"))
        jniLibs.setSrcDirs(folders("jniLibDirs"))
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    androidResources {
        // The plugin's default pattern also leaves out names like `_CodeSignature` (any folder starting with `_`),
        // `backup~`, `thumbs.db` and `*.scc`, which the app's bundle may have and lists in AndroidKit/Bundle.index.
        // Leave out only hidden files, as Tools/BundlePacker does.
        ignoreAssetsPattern = "!.*"
    }

    packaging {
        // Stored uncompressed and page-aligned, so they load straight from the APK (extractNativeLibs="false").
        jniLibs.useLegacyPackaging = false
    }

    lint {
        checkReleaseBuilds = false
        abortOnError = false
    }
}

// DEPENDENCIES: one a line, `group:name:version` (an implementation dependency) or `<configuration> group:name:version`
// (`runtimeOnly androidx.browser:browser:1.10.0`), or a path to an .aar or .jar file. `#` starts a comment.
setting("dependencies")?.let { list ->
    val listFile = file(list)
    listFile.readLines().map { it.substringBefore("#").trim() }.filter { it.isNotEmpty() }.forEach { line ->
        val parts = line.split(Regex("\\s+"), limit = 2)
        // `[runtimeOnly]` works too, as the configuration's name in brackets.
        val (configuration, notation) =
            if (parts.size == 2) parts[0].removeSurrounding("[", "]") to parts[1].trim() else "implementation" to parts[0]
        if (configurations.findByName(configuration) == null) {
            throw GradleException("$list: no configuration named \"$configuration\" (in \"$line\"); use one such as implementation, runtimeOnly or compileOnly")
        }
        if (notation.endsWith(".aar") || notation.endsWith(".jar")) {
            dependencies.add(configuration, files(listFile.parentFile.resolve(notation)))
        } else {
            dependencies.add(configuration, notation)
        }
    }
}

// GRADLE_EXTRA: a Gradle script of the app's own, applied last (more android { } settings, dependencies, tasks).
setting("extraScript")?.let { apply(from = it) }
