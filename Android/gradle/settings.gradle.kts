// AndroidKit's Gradle packaging project (see build.gradle.kts). Scripts/package-gradle.sh copies these files into a
// staging folder and runs Gradle there, passing everything as -Pandroidkit.* properties.
pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
    plugins {
        id("com.android.application") version (providers.gradleProperty("androidkit.agpVersion").orNull ?: "9.5.3")
    }
}

dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
        // MAVEN_REPOS: the app's own repositories (space-separated URLs).
        providers.gradleProperty("androidkit.repositories").orNull?.split(" ")?.filter { it.isNotBlank() }?.forEach { url ->
            maven { setUrl(url) }
        }
    }
}

// Gradle leaves names like `backup~`, `#notes#` and `CVS` out of every file tree, the assets included, but the app's
// bundle lists them in AndroidKit/Bundle.index. Keep them all but hidden ones, which Tools/BundlePacker leaves out too.
for (pattern in org.apache.tools.ant.DirectoryScanner.getDefaultExcludes()) {
    if (!pattern.substringAfterLast("/").startsWith(".")) org.apache.tools.ant.DirectoryScanner.removeDefaultExclude(pattern)
}

rootProject.name = providers.gradleProperty("androidkit.projectName").orNull ?: "app"
