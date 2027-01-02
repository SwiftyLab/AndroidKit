#if canImport(SwiftJava)
import SwiftJava

// Android's `android.os.Build` and `Build.VERSION`, declared with swift-java's macros, the way `swift-java wrap-java`
// writes wrappers for a JAR or AAR. Only in builds with HELLOUIKIT_SWIFT_JAVA=1.

@JavaClass("android.os.Build")
open class AndroidBuild: JavaObject {}

extension JavaClass<AndroidBuild> {
    @JavaStaticField(isFinal: true)
    public var MANUFACTURER: String

    @JavaStaticField(isFinal: true)
    public var MODEL: String
}

@JavaClass("android.os.Build$VERSION")
open class AndroidBuildVersion: JavaObject {}

extension JavaClass<AndroidBuildVersion> {
    @JavaStaticField(isFinal: true)
    public var SDK_INT: Int32

    @JavaStaticField(isFinal: true)
    public var RELEASE: String
}

enum SwiftJavaDemo {
    /// The device, as Java sees it, or why it couldn't be asked. swift-java adopts the app's running VM.
    static func describeDevice() -> String {
        do {
            let environment = try JavaVirtualMachine.shared().environment()
            let build = try JavaClass<AndroidBuild>(environment: environment)
            let version = try JavaClass<AndroidBuildVersion>(environment: environment)
            return "swift-java: \(build.MANUFACTURER) \(build.MODEL), Android \(version.RELEASE) (API \(version.SDK_INT))"
        } catch {
            return "swift-java: \(error)"
        }
    }
}
#endif
