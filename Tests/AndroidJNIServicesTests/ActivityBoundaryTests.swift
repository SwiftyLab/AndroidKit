#if os(Android)
import Android
@testable import AndroidJNIServices
import CAndroidNDK
import Testing
import UIKitPlatform

/// The device package runner is a standalone process without an activity. Model a VM
/// that can attach the caller but cannot reserve any local references. No real Java
/// objects or shared class caches are used by these synchronous tests.
@Suite(.serialized) struct ActivityBoundaryTests {
    @Test func missingJavaFieldsAndNullElementsPreserveArrayPositions() {
        var functions = JNINativeInterface()
        functions.GetArrayLength = { _, _ in 2 }
        functions.GetObjectArrayElement = { _, _, _ in nil }
        functions.GetFieldID = { _, _, _, _ in nil }
        functions.ExceptionCheck = { _ in 0 }
        functions.IsInstanceOf = { _, object, type in object == type ? 1 : 0 }
        withUnsafePointer(to: &functions) { table in
            var environment: JNIEnv? = table
            withUnsafeMutablePointer(to: &environment) { env in
                let object = UnsafeMutableRawPointer(env)
                let type = JavaClass("test/Editor", global: object)
                let jni = JNI(env: env)
                #expect(jni.strings(object) == ["", ""])
                #expect(jni.objectField(object, type, "missing", "Ljava/lang/Object;") == nil)
                #expect(jni.isInstance(object, of: type))
            }
        }
    }

    @MainActor @Test func failedLocalFramesRejectActionsWithoutLeavingAnActivityAttached() throws {
        try #require(JNI.vm == nil)
        var functions = JNINativeInterface()
        functions.PushLocalFrame = { _, _ in JNI_ERR }
        functions.ExceptionCheck = { _ in 0 }
        try withUnsafePointer(to: &functions) { table in
            var environment: JNIEnv? = table
            try withUnsafeMutablePointer(to: &environment) { env in
                var invocation = JNIInvokeInterface()
                invocation.reserved0 = UnsafeMutableRawPointer(env)
                invocation.GetEnv = { vm, result, _ in
                    result?.pointee = vm?.pointee?.pointee.reserved0
                    return JNI_OK
                }
                try withUnsafePointer(to: &invocation) { methods in
                    var vm: JavaVM? = methods
                    try withUnsafeMutablePointer(to: &vm) { handle in
                        var activity = ANativeActivity()
                        activity.vm = handle
                        activity.clazz = UnsafeMutableRawPointer(env)
                        let context = ActivityContext(activity: UnsafeMutableRawPointer(env))
                        let accessibility = JNIAccessibility(context)
                        let input = JNITextInput(context)
                        #expect(!input.hasInputConnection)
                        #expect(input.committedText(nativeEvent: 0) == nil)
                        #expect(!accessibility.exposesElements)
                        // Resolve the SDK default before attaching, without doing any class lookups.
                        #expect(context.sdkLevel == 30)
                        JNI.vm = handle
                        defer { JNI.vm = nil }
                        try #require(JNI.current()?.env == env)
                        #expect(!input.setKeyboardVisible(true))
                        #expect(input.committedText(nativeEvent: 0) == nil)
                        let tab = BrowserTabRequest(url: "https://example.invalid/")
                        #expect(!JNIBrowser(context: context).openTab(tab))
                        let exits = try #require(JNIAppExits(activity: &activity))
                        // Cache the API-level fallback before querying the attached VM.
                        JNI.vm = nil
                        #expect(exits.exitRecords().isEmpty)
                        JNI.vm = handle
                        #expect(exits.exitRecords().isEmpty)
                        let system = JNISystem(context)
                        #expect(system.device.model == "Android" && system.device.apiLevel == 30)
                        #expect(!system.canOpen(url: "fixture://entry"))
                        #expect(!system.open(url: "fixture://entry", nonBrowserOnly: true))
                        #expect(!system.openAppSettings())
                        #expect(!system.canOpenSystemSettings(action: "android.settings.SETTINGS"))
                        #expect(!system.openSystemSettings(action: "android.settings.SETTINGS"))
                        #expect(!accessibility.setScreenPinned(true))
                        #expect(!JNIHaptics(context).perform(.selection))
                        let sharing = try #require(JNISharing(activity: &activity))
                        #expect(!sharing.share([.text("Draft")], subject: nil, title: nil))
                    }
                }
            }
        }
        #expect(JNI.current() == nil)
    }

    // Each Java failure must be consumed once. A stale exception aborts the next JNI operation.
    @Test func exceptionsDiscardPartialResultsAndClearTheEnvironment() {
        var functions = JNINativeInterface()
        functions.ExceptionCheck = { env in
            env!.pointee!.pointee.reserved0!.assumingMemoryBound(to: UInt8.self).pointee
        }
        functions.ExceptionOccurred = { _ in nil }
        functions.ExceptionClear = { env in
            env!.pointee!.pointee.reserved0!.assumingMemoryBound(to: UInt8.self).pointee = 0
        }
        functions.FindClass = { _, _ in nil }
        functions.GetFieldID = { env, _, _, _ in OpaquePointer(env) }
        functions.GetStaticFieldID = { env, _, _, _ in OpaquePointer(env) }
        functions.GetMethodID = { env, _, _, _ in OpaquePointer(env) }
        functions.GetStaticMethodID = { _, _, _, _ in nil }
        functions.GetIntField = { _, _, _ in 42 }
        functions.GetStaticIntField = { _, _, _ in 42 }
        functions.GetFloatField = { _, _, _ in 1.5 }
        functions.GetObjectField = { _, object, _ in object }
        functions.GetStringLength = { _, _ in 1 }
        functions.GetStringRegion = { _, _, _, _, buffer in buffer?.pointee = 65 }
        functions.NewObjectA = { _, cls, _, _ in cls }
        functions.PushLocalFrame = { _, _ in JNI_ERR }
        functions.RegisterNatives = { _, _, _, _ in JNI_OK }

        var pending: UInt8 = 0
        withUnsafeMutablePointer(to: &pending) { flag in
            functions.reserved0 = UnsafeMutableRawPointer(flag)
            withUnsafePointer(to: &functions) { table in
                var environment: JNIEnv? = table
                withUnsafeMutablePointer(to: &environment) { env in
                    let jni = JNI(env: env)
                    let object = UnsafeMutableRawPointer(env)
                    let cls = JavaClass("test/Item", global: object)
                    func fails(_ read: () -> Bool) {
                        flag.pointee = 1
                        #expect(read())
                        #expect(flag.pointee == 0)
                    }
                    fails { JavaClass("test/Missing").ref(jni) == nil }
                    fails { cls.staticMethod(jni, "missing", "()V") == nil }
                    fails { jni.new(cls, "()V", []) == nil }
                    fails { jni.intField(object, cls, "count") == nil }
                    fails { jni.staticIntField(cls, "size") == nil }
                    fails { jni.floatField(object, cls, "width") == nil }
                    fails { jni.objectField(object, cls, "name", "Ljava/lang/String;") == nil }
                    fails { jni.string(object) == nil }
                    fails { !jni.registerNatives(cls, []) }
                    fails { jni.withLocalFrame { 1 } == nil }
                    #expect(jni.intField(object, cls, "count") == 42)
                    #expect(jni.string(object) == "A")
                }
            }
        }
    }

    @Test func handshakeFailureWithoutJavaDescriptionStillReportsItsContext() throws {
        // No sockets or certificates are needed to check Java exception classification.
        var functions = JNINativeInterface()
        functions.ExceptionCheck = { env in
            env!.pointee!.pointee.reserved0!.assumingMemoryBound(to: UInt8.self).pointee
        }
        functions.ExceptionOccurred = { env in UnsafeMutableRawPointer(env) }
        functions.ExceptionClear = { env in
            env!.pointee!.pointee.reserved0!.assumingMemoryBound(to: UInt8.self).pointee = 0
        }
        functions.IsInstanceOf = { _, object, cls in object == cls ? 1 : 0 }
        functions.CallObjectMethodA = { _, _, _, _ in nil }
        functions.DeleteLocalRef = { _, _ in }
        var pending: UInt8 = 1
        try withUnsafeMutablePointer(to: &pending) { flag in
            functions.reserved0 = UnsafeMutableRawPointer(flag)
            try withUnsafePointer(to: &functions) { table in
                var environment: JNIEnv? = table
                try withUnsafeMutablePointer(to: &environment) { env in
                    let jni = JNI(env: env)
                    let other = UnsafeMutableRawPointer(flag)
                    let method = OpaquePointer(flag)
                    let ids = JNITLSService.IDs(
                        socket: other, inetSocketAddress: other, inetAddress: other, sslSocketFactory: other,
                        sslSocket: other, https: other, verifier: other, input: other, output: other,
                        unknownHost: other, connectRefused: other, timeout: other, noRoute: other,
                        sslHandshake: UnsafeMutableRawPointer(env), peerUnverified: other,
                        socketInit: method, socketConnect: method, socketClose: method, getInputStream: method,
                        getOutputStream: method, getPort: method, getLocalPort: method, getInetAddress: method,
                        getLocalAddress: method, addressInit: method, hostAddress: method, factoryDefault: method,
                        createLayered: method, startHandshake: method, getSession: method, defaultVerifier: method,
                        verify: method, read: method, write: method, flush: method, toString: method)
                    let issue = try #require(JNITLSService.takeError(jni, ids, "handshake"))
                    #expect(issue.kind == .handshake && issue.message == "handshake")
                    #expect(JNITLSService.takeError(jni, ids, "next operation") == nil)
                    flag.pointee = 1
                    let certificate = try #require(JNITLSService.takeError(jni, ids, "certificate rejected"))
                    #expect(certificate.kind == .certificate && flag.pointee == 0)
                }
            }
        }
    }
}
#endif
