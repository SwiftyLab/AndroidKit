#if os(Android)
import Android
@testable import AndroidJNIServices
@preconcurrency import CAndroidNDK
import Dispatch
import Foundation
import Security
import Testing
import UIKitPlatform
import XCTest

// JavaClass caches class and method identities for the life of the process. This suite
// runs alone in a second invocation of the device package executable, never in an APK.
private let isolatedRun = ProcessInfo.processInfo.environment["ANDROIDKIT_ISOLATED_JNI_TESTS"] == "1"

// XCTest's synchronous entry point runs on the original process thread. On
// Android the dispatch main queue alone doesn't satisfy Thread.isMainThread.
final class IsolatedConnectivityTests: XCTestCase {
    func testRejectedSubscriptionLookupCachesTheNegativeAnswer() throws {
        try XCTSkipUnless(isolatedRun, "Requires a dedicated process for the connectivity singleton")
        let test = "AndroidJNIServicesTests.IsolatedConnectivityTests/testRejectedSubscriptionLookupCachesTheNegativeAnswer"
        guard Array(CommandLine.arguments.dropFirst()) == [test], Thread.isMainThread,
              JNI.vm == nil, JNIConnectivity.current == nil else {
            return XCTFail("Expected the isolated main-thread runner")
        }
        let fixture = BridgeFixture()
        try fixture.withActivity { activity, _ in
            fixture.fault = .registration
            let service = try XCTUnwrap(JNIConnectivity.shared(activity: activity))
            let cleared = fixture.cleared
            fixture.fault = .frame
            XCTAssertFalse(service.supportsEmbeddedSubscriptions())
            XCTAssertEqual(fixture.cleared, cleared + 1)
            fixture.fault = .none
            XCTAssertFalse(service.supportsEmbeddedSubscriptions())
            XCTAssertFalse(fixture.pending)
            XCTAssertEqual(fixture.frames, 0)
        }
        XCTAssertNil(JNI.vm)
    }
}

@Suite(.serialized, .enabled(if: isolatedRun))
struct IsolatedServiceLifecycleTests {
    @MainActor @Test func servicesRecoverFromRejectedCallsAndDisposeOfPendingWork() async throws {
        let arguments = CommandLine.arguments
        try #require(arguments.contains("--no-parallel"))
        try #require(arguments.filter { $0 == "--filter" }.count == 1)
        let index = try #require(arguments.firstIndex(of: "--filter"))
        try #require(arguments.dropFirst(index + 1).first == "IsolatedServiceLifecycleTests")
        try #require(JNI.vm == nil)
        let fixture = BridgeFixture()
        try fixture.withActivity { activity, jni in
            defer { JNIServices.activityDestroyed() }
            try self.lookupFailures(fixture)
            try self.platformCalls(fixture, activity, jni)
            try self.bridgeRegistration(fixture, activity, jni)
            try self.documentOperations(fixture, activity, jni)
            try self.locationCallbacks(fixture, activity, jni)
            try self.discoveryCallbacks(fixture, activity, jni)
        }
        try keystoreServiceFailures()
        try await credentialFailures()
        try await detachedServices(fixture)
        #expect(JNI.vm == nil && JNI.current() == nil)
        #expect(fixture.frames == 0 && !fixture.pending)
        #expect(JNILocation.handlers.isEmpty && JNIDocuments.pending.isEmpty)
    }
}

// Only the local frame stack and selected service responses are modeled. No JVM
// functions, Android services, network connections or files are used.
private final class BridgeFixture {
    typealias Env = UnsafeMutablePointer<JNIEnv?>?
    typealias ResultCallback = @convention(c) (Env, jclass?, jlong, jint, jstring?) -> Void
    // Opaque JNI identities can be cached by JavaClass. They never point to stack storage.
    private final class Identity: Sendable {
        static let instance = Identity()
        static let sliceActivation = Identity()
        static let passwordRequest = Identity()
    }
    private static var object: UnsafeMutableRawPointer { Unmanaged.passUnretained(Identity.instance).toOpaque() }
    private static func state(_ env: Env) -> BridgeFixture {
        Unmanaged<BridgeFixture>.fromOpaque(env!.pointee!.pointee.reserved0!).takeUnretainedValue()
    }

    enum Fault {
        case none, missingClass, missingMethod, construction, registration, frame, array, element, fields
        case missingCipher, unknownException
    }
    var fault = Fault.none
    typealias StateCallback = @convention(c) (Env, jclass?, jint) -> Void
    typealias StringCallback = @convention(c) (Env, jclass?, jstring?) -> Void
    var callState: StateCallback?
    var deliver: StringCallback?
    var respond: StringCallback?
    var rejectRequests = false
    var failComposition = false
    typealias CredentialCallback = @convention(c) (Env, jclass?, jlong, jint, jstring?, jstring?) -> Void
    var credentialResult: CredentialCallback?
    var credentialToken: Int64?
    var rejectFrameAfter: Int?
    var sliceToken: Int64?
    var frames = 0
    var pending = false
    var cleared = 0
    var callbacks = [String: ResultCallback]()
    var primitives = [Int32]()
    var intResult: Int32 = 0
    var failIntQueries = false
    var integers: [Int32] = []
    typealias HitTest = @convention(c) (Env, jclass?, jfloat, jfloat) -> jint
    typealias CapsMode = @convention(c) (Env, jclass?, jint) -> jint
    var hitTest: HitTest?
    var capsMode: CapsMode?
    var captureListenerToken = false
    var listenerToken: Int64?
    var failBoolQueries = false
    var voidCalls = 0
    var input = ""

    private func methods() -> JNINativeInterface {
        var f = JNINativeInterface()
        f.reserved0 = Unmanaged.passUnretained(self).toOpaque()
        f.PushLocalFrame = { env, _ in
            let vm = BridgeFixture.state(env)
            if let remaining = vm.rejectFrameAfter {
                if remaining == 0 {
                    vm.rejectFrameAfter = nil
                    vm.pending = true
                    return JNI_ERR
                }
                vm.rejectFrameAfter = remaining - 1
            }
            if vm.fault == .frame {
                vm.pending = true
                return JNI_ERR
            }
            vm.frames += 1
            return JNI_OK
        }
        f.PopLocalFrame = { env, result in BridgeFixture.state(env).frames -= 1; return result }
        f.ExceptionCheck = { env in BridgeFixture.state(env).pending ? 1 : 0 }
        f.ExceptionOccurred = { env in
            BridgeFixture.state(env).fault == .unknownException ? BridgeFixture.object : nil
        }
        f.GetObjectClass = { _, _ in nil }
        f.ExceptionClear = { env in
            let vm = BridgeFixture.state(env)
            vm.pending = false
            vm.cleared += 1
        }
        f.FindClass = { env, name in
            let vm = BridgeFixture.state(env)
            if vm.fault == .missingCipher, let name, String(cString: name) == "javax/crypto/Cipher" { return nil }
            if vm.fault == .unknownException { vm.pending = true; return nil }
            if vm.fault == .missingClass { vm.pending = true; return nil }
            return BridgeFixture.object
        }
        f.NewGlobalRef = { _, value in value }
        f.DeleteGlobalRef = { _, _ in }
        f.DeleteLocalRef = { _, _ in }
        f.GetMethodID = { env, _, _, _ in
            let vm = BridgeFixture.state(env)
            if vm.fault == .missingMethod { vm.pending = true; return nil }
            return OpaquePointer(BridgeFixture.object)
        }
        f.GetStaticMethodID = { _, _, name, signature in
            if let name, let signature, String(cString: name) == "request",
               String(cString: signature) == "(Landroid/app/Activity;J)V" {
                return OpaquePointer(Unmanaged.passUnretained(Identity.passwordRequest).toOpaque())
            }
            if let name, let signature, String(cString: name) == "activate",
               String(cString: signature) == "(Landroid/content/Context;IJ)Ljava/lang/Object;" {
                return OpaquePointer(Unmanaged.passUnretained(Identity.sliceActivation).toOpaque())
            }
            return OpaquePointer(BridgeFixture.object)
        }
        f.GetFieldID = { _, _, _, _ in OpaquePointer(BridgeFixture.object) }
        f.GetStaticFieldID = { _, _, _, _ in OpaquePointer(BridgeFixture.object) }
        f.GetStaticIntField = { env, _, _ in
            let vm = BridgeFixture.state(env)
            if vm.fault == .fields { vm.pending = true }
            return 35
        }
        f.GetStaticObjectField = { env, _, _ in
            if BridgeFixture.state(env).fault == .fields { BridgeFixture.state(env).pending = true }
            return nil
        }
        f.GetIntField = { _, _, _ in 0x20 }
        f.GetObjectField = { _, _, _ in BridgeFixture.object }
        f.IsInstanceOf = { _, _, _ in 1 }
        f.NewObjectA = { env, _, _, _ in BridgeFixture.state(env).fault == .construction ? nil : BridgeFixture.object }
        f.CallObjectMethodA = { _, _, _, _ in BridgeFixture.object }
        f.CallStaticObjectMethodA = { env, _, method, args in
            let vm = BridgeFixture.state(env)
            if method == OpaquePointer(Unmanaged.passUnretained(Identity.sliceActivation).toOpaque()) {
                vm.sliceToken = args?[2].j
            }
            if vm.captureListenerToken {
                vm.listenerToken = args?[1].j
                vm.captureListenerToken = false
            }
            return BridgeFixture.object
        }
        f.CallStaticBooleanMethodA = { env, _, _, _ in BridgeFixture.state(env).rejectRequests ? 0 : 1 }
        f.IsSameObject = { _, lhs, rhs in lhs == rhs ? 1 : 0 }
        f.CallBooleanMethodA = { env, _, _, _ in
            if BridgeFixture.state(env).failBoolQueries { BridgeFixture.state(env).pending = true }
            return 1
        }
        f.CallIntMethodA = { env, _, _, _ in
            let vm = BridgeFixture.state(env)
            if !vm.integers.isEmpty { return vm.integers.removeFirst() }
            if vm.failIntQueries { vm.pending = true }
            return vm.intResult
        }
        f.CallStaticIntMethodA = { env, _, _, _ in
            let vm = BridgeFixture.state(env)
            if vm.failComposition { vm.pending = true }
            return vm.intResult
        }
        f.CallLongMethodA = { env, _, _, _ in BridgeFixture.state(env).pending = true; return 0 }
        f.CallVoidMethodA = { env, _, _, _ in BridgeFixture.state(env).voidCalls += 1 }
        f.CallStaticVoidMethodA = { env, _, method, args in
            let vm = BridgeFixture.state(env)
            vm.voidCalls += 1
            if method == OpaquePointer(Unmanaged.passUnretained(Identity.passwordRequest).toOpaque()) {
                vm.credentialToken = args?[1].j
            }
        }
        f.NewString = { _, _, _ in BridgeFixture.object }
        f.GetStringLength = { env, _ in jsize(BridgeFixture.state(env).input.utf16.count) }
        f.GetStringRegion = { env, _, start, length, destination in
            for (i, unit) in BridgeFixture.state(env).input.utf16.dropFirst(Int(start)).prefix(Int(length)).enumerated() {
                destination?[i] = unit
            }
        }
        f.NewObjectArray = { env, _, _, _ in
            if BridgeFixture.state(env).fault == .array { BridgeFixture.state(env).pending = true; return nil }
            return BridgeFixture.object
        }
        f.SetObjectArrayElement = { env, _, _, _ in
            if BridgeFixture.state(env).fault == .element { BridgeFixture.state(env).pending = true }
        }
        f.GetArrayLength = { _, _ in 0 }
        f.NewIntArray = { _, _ in BridgeFixture.object }
        f.SetIntArrayRegion = { env, _, _, length, values in
            BridgeFixture.state(env).primitives.append(contentsOf: UnsafeBufferPointer(start: values, count: Int(length)))
        }
        f.RegisterNatives = { env, _, table, count in
            let vm = BridgeFixture.state(env)
            if vm.fault == .registration {
                vm.pending = true
                return JNI_OK
            }
            for record in UnsafeBufferPointer(start: table, count: Int(count)) {
                guard let name = record.name, let signature = record.signature, let fn = record.fnPtr else { continue }
                // Recover only the C calling convention explicitly advertised by this registration.
                switch (String(cString: name), String(cString: signature)) {
                case ("nativeResult", "(JILjava/lang/String;Ljava/lang/String;)V"):
                    vm.credentialResult = unsafeBitCast(fn, to: CredentialCallback.self)
                case ("nativeCallState", "(I)V"): vm.callState = unsafeBitCast(fn, to: StateCallback.self)
                case ("nativeDeliver", "(Ljava/lang/String;)V"): vm.deliver = unsafeBitCast(fn, to: StringCallback.self)
                case ("nativeRespond", "(Ljava/lang/String;)V"): vm.respond = unsafeBitCast(fn, to: StringCallback.self)
                case ("nativeHitTest", "(FF)I"): vm.hitTest = unsafeBitCast(fn, to: HitTest.self)
                case ("nativeCursorCapsMode", "(I)I"): vm.capsMode = unsafeBitCast(fn, to: CapsMode.self)
                case (let key, "(JILjava/lang/String;)V"): vm.callbacks[key] = unsafeBitCast(fn, to: ResultCallback.self)
                default: break
                }
            }
            return JNI_OK
        }
        return f
    }

    func withActivity(_ body: (UnsafeMutablePointer<ANativeActivity>, JNI) throws -> Void) throws {
        var functions = methods()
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
                        activity.clazz = Self.object
                        JNI.vm = handle
                        defer { JNI.vm = nil }
                        let jni = try #require(JNI.current())
                        try body(&activity, jni)
                    }
                }
            }
        }
    }
}

private extension IsolatedServiceLifecycleTests {
    @MainActor func keystoreServiceFailures() throws {
        // No device keys are used. A transient provider outage must leave the stored
        // payload available for a retry, even when no Java diagnostic can be read.
        try #require(AndroidKeystoreCipher.javaVM == nil && auk_activity == nil)
        let vm = BridgeFixture()
        try vm.withActivity { activity, _ in
            AndroidKeystoreCipher.javaVM = UnsafeMutableRawPointer(activity.pointee.vm)
            auk_activity = activity
            defer {
                auk_activity = nil
                AndroidKeystoreCipher.javaVM = nil
            }
            let cipher = AndroidKeystoreCipher(alias: "session")
            vm.fault = .missingCipher
            let reason = "no class javax/crypto/Cipher"
            #expect(throws: KeychainStorageError.writeFailed(reason)) { try cipher.seal(Data([42])) }
            #expect(throws: KeychainStorageError.unavailable(reason)) { try cipher.open(Data([1, 1, 2, 3])) }

            vm.fault = .unknownException
            #expect(!SecureHardwareKeys.isAvailable)
            #expect(throws: KeychainStorageError.unavailable("can't read the Keystore: FindClass(java/security/KeyStore) threw an exception")) {
                try cipher.open(Data([1, 1, 2, 3]))
            }
            vm.fault = .none
            // BIOMETRIC_ERROR_NONE_ENROLLED is a concrete answer from the recovered service.
            vm.intResult = 11
            #expect(DeviceOwnerAuthentication.canAuthenticate(DeviceOwnerAuthentication.strongBiometrics) == 11)
            #expect(vm.frames == 0 && !vm.pending)
        }
        #expect(AndroidKeystoreCipher.javaVM == nil && auk_activity == nil)
    }

    func lookupFailures(_ vm: BridgeFixture) throws {
        // A new client for each failure avoids the negative cache of a previous load.
        // Construction is the furthest any attempt gets, before a socket can be opened.
        for fault in [BridgeFixture.Fault.missingClass, .missingMethod, .construction] {
            vm.fault = fault
            let client = JNITLSService()
            do {
                _ = try client.open(host: "example.invalid", port: 443, timeout: 0)
                Issue.record("Socket construction unexpectedly succeeded")
            } catch {
                if fault == .construction {
                    #expect(error.kind == .io && error.message == "new Socket")
                } else {
                    #expect(error.kind == .handshake)
                }
            }
            #expect(!vm.pending && vm.frames == 0)
        }
        #expect(vm.cleared == 2)
        vm.fault = .none
    }

    func platformCalls(_ vm: BridgeFixture, _ activity: UnsafeMutablePointer<ANativeActivity>, _ jni: JNI) throws {
        let object = try #require(activity.pointee.clazz)
        let context = ActivityContext(activity: object)
        let system = JNISystem(context)
        vm.fault = .fields
        let profile = system.device
        #expect(profile.apiLevel == 30 && profile.model == "Android")
        #expect(profile.manufacturer.isEmpty && profile.systemVersion.isEmpty)
        #expect(!vm.pending)
        vm.fault = .none
        vm.failIntQueries = true
        let appearance = try #require(system.systemAppearance())
        #expect(appearance.isDark && !appearance.isRightToLeft)
        let battery = try #require(system.battery())
        #expect(battery.level == -1 && battery.state == .unknown)
        vm.input = "fixture://schedule"
        #expect(system.takeLaunchIntent()?.url == vm.input)
        #expect(system.takeLaunchIntent() == nil)
        vm.input = ""
        vm.failBoolQueries = true
        let geometry = try #require(JNIWindowInsets(context).currentInsets())
        #expect(!geometry.isKeyboardVisible)
        vm.failBoolQueries = false
        let exits = try #require(JNIAppExits(activity: activity))
        vm.integers = [1, 999]
        let records = exits.exitRecords()
        let record = try #require(records.first)
        #expect(records.count == 1 && record.reason == .unknown)
        #expect(record.pid == 0 && record.rssKilobytes == 0 && record.timestamp.timeIntervalSince1970 == 0)
        vm.failIntQueries = false
        let haptics = JNIHaptics(context)
        for style in [0, 1, 2, 3, 4] {
            #expect(haptics.perform(.impact(style: style, intensity: 0.5)))
        }
        #expect(vm.primitives == [7, 1, 3, 7, 3])
        let features = try #require(JNIDeviceFeatures.shared(activity: activity))
        let clipboard = JNIClipboard(context)
        let manager = try #require(context.systemService(jni, "clipboard"))
        vm.fault = .frame
        #expect(clipboard.items().isEmpty && !clipboard.hasText)
        let faces = features.detectFaces(argb: [0, 0, 0, 0], width: 2, height: 2, maximumCount: 1)
        #expect(faces.isEmpty)
        #expect(context.systemService(jni, "clipboard") == manager)
        vm.fault = .none
        #expect(!vm.pending && vm.frames == 0)
    }

    func bridgeRegistration(_ vm: BridgeFixture, _ activity: UnsafeMutablePointer<ANativeActivity>, _ jni: JNI) throws {
        let object = try #require(activity.pointee.clazz)
        try #require(JNIDocuments.forActivity(activity) != nil)
        let before = vm.cleared
        vm.fault = .registration
        #expect(JNITextInputBridge.make(activity: object) == nil)
        #expect(JNIAccessibilityBridge.make(activity: object) == nil)
        #expect(JNIMedia(activity: activity) == nil)
        #expect(JNIUserNotifications(activity: activity) == nil)
        #expect(!vm.pending && vm.cleared == before + 4)
        // Let setup retain the application context and phone manager, then reject the
        // first SIM query. Failure to register the network listener is independent.
        vm.rejectFrameAfter = 1
        let connectivity = try #require(JNIConnectivity.shared(activity: activity))
        #expect(vm.rejectFrameAfter == nil && vm.cleared == before + 6)
        #expect(connectivity.currentPath() == nil && !vm.pending)
        vm.fault = .frame
        #expect(!connectivity.supportsEmbeddedSubscriptions())
        #expect(connectivity.cellularProvider() == nil && connectivity.dataNetworkType() == nil)
        let keyboard = JNITextInput(ActivityContext(activity: object))
        #expect(!keyboard.hasInputConnection)
        vm.fault = .none
        #expect(keyboard.setKeyboardVisible(true))
        #expect(keyboard.setKeyboardVisible(false))
        vm.input = "City 📍"
        #expect(keyboard.committedText(nativeEvent: 5) == vm.input)
        vm.input = ""
        try failedComposition(keyboard, vm)
        let phone = try #require(JNICallState.shared(activity: activity))
        let initial = vm.voidCalls
        let states = Events<PhoneCallState>()
        let otherStates = Events<PhoneCallState>()
        let state = try #require(vm.callState)
        let first = try #require(phone.addObserver { states.append($0) })
        let second = try #require(phone.addObserver { otherStates.append($0) })
        state(jni.env, nil, 99)
        state(jni.env, nil, 1)
        #expect(first != second)
        phone.removeObserver(first)
        #expect(vm.voidCalls == initial)
        state(jni.env, nil, 2)
        phone.removeObserver(second)
        state(jni.env, nil, 0)
        #expect(states.values == [.ringing])
        #expect(otherStates.values == [.ringing, .offHook])
        #expect(vm.voidCalls == initial + 1)
        vm.fault = .none
        func readAccessibility() {
            let service = JNIAccessibility(ActivityContext(activity: object))
            vm.failIntQueries = true
            #expect(!service.currentStatus().isScreenPinned)
            vm.failIntQueries = false
        }
        readAccessibility()
        let hitTest = try #require(vm.hitTest)
        #expect(hitTest(jni.env, nil, 45, 25) == JNIAccessibilityBridge.none)
        let bridge = try #require(JNITextInputBridge.make(activity: object))
        let capsMode = try #require(vm.capsMode)
        #expect(capsMode(jni.env, nil, 7) == 0)
        let calls = vm.voidCalls
        bridge.hide(jni)
        #expect(vm.voidCalls == calls + 1)
        vm.failIntQueries = true
        let missing = bridge.keys(from: object, jni)
        #expect(missing.count == 1 && missing.first?.isDown == true)
        #expect(missing.first?.timestamp == 0 && missing.first?.characters == "")
        vm.failIntQueries = false
        vm.intResult = 2
        let repeated = bridge.keys(from: object, jni)
        #expect(repeated.map(\.isDown) == [true, false, true, false])
        vm.intResult = 0
        let checker = try #require(JNITextServices(activity: activity))
        for fault in [BridgeFixture.Fault.array, .element] {
            vm.fault = fault
            let count = vm.cleared
            let result = checker.checkSpelling(["café"], language: "fr", suggestionLimit: 2)
            #expect(result == nil && vm.cleared == count + 1 && !vm.pending)
        }
        vm.fault = .frame
        #expect(checker.spellCheckerLanguages.isEmpty && checker.inputLanguages().isEmpty)
        vm.fault = .none
        #expect(jni.stringArray(["café", ""]) != nil)
    }
}

private extension IsolatedServiceLifecycleTests {
    func documentOperations(_ vm: BridgeFixture, _ activity: UnsafeMutablePointer<ANativeActivity>, _ jni: JNI) throws {
        let documents = try #require(JNIDocuments.forActivity(activity))
        let notifications = try #require(JNIUserNotifications(activity: activity))
        let deliver = try #require(vm.deliver)
        let respond = try #require(vm.respond)
        var received = [String]()
        notifications.onDeliverWhileActive = { received.append("posted " + $0) }
        notifications.onResponse = { received.append("opened " + $0) }
        vm.input = #"{"id":"arrival"}"#
        deliver(jni.env, nil, nil)
        deliver(jni.env, nil, activity.pointee.clazz)
        respond(jni.env, nil, activity.pointee.clazz)
        notifications.onResponse = nil
        respond(jni.env, nil, activity.pointee.clazz)
        #expect(received == ["posted " + vm.input, "opened " + vm.input])
        vm.input = ""
        let apps = try #require(JNISystemApps(activity: activity))
        let media = try #require(JNIMedia(activity: activity))
        let capture = try #require(JNICapture(activity: activity))
        let assets = try #require(JNIMediaAssets(activity: activity))
        let speech = try #require(JNISpeech.forActivity(activity))
        let audio = try #require(JNIAudioRoutes(activity: activity))
        let contacts = try #require(JNIContacts.forActivity(activity))
        let result = try #require(vm.callbacks["nativeResult"])
        let pdf = "ticket.pdf"
        let photo = "photo.jpg"
        let identifier = "content://fixture/1"
        let request = LocalNotificationRequest(identifier: "arrival", title: nil, body: "Next stop",
            fireDate: 123, repeatInterval: 0, playsSound: false, payload: "{}")
        var events = [PrintOutcome]()
        var calls = 0
        vm.fault = .frame
        let picked = documents.pickMedia(images: true, videos: false, limit: 1, copyTo: "photos") { _ in calls += 1 }
        let captured = documents.capture(video: false, front: false, maximumDuration: 0, outputPath: photo) { _ in calls += 1 }
        let saved = documents.saveToPhotos(path: photo, mimeType: "image/jpeg", isVideo: false) { _ in calls += 1 }
        let printed = documents.printPDF(path: pdf, jobName: "Trip") { events.append($0) }
        #expect(!picked && !captured && !saved && !printed)
        #expect(!documents.viewFile(path: pdf, mimeType: "application/pdf", chooserTitle: nil))
        #expect(!documents.shareFiles(paths: [pdf], mimeTypes: ["application/pdf"], text: nil, subject: nil, title: nil))
        #expect(!documents.schedule(request))
        #expect(notifications.deliveredNotifications() == "[]" && notifications.authorizationStatus == 1)
        #expect(contacts.defaultContainerIdentifier() == "local")
        #expect(audio.availableInputs.isEmpty)
        #expect(!capture.setTorch(camera: "rear", on: true, level: 0.4))
        let speaking = speech.speak(text: "Next", voice: nil, language: "en", rate: 1, pitch: 1, volume: 1) { _ in calls += 1 }
        let recording = speech.synthesize(text: "Next", voice: nil, language: nil, rate: 1, pitch: 1, to: "voice.wav") { _ in calls += 1 }
        #expect(!speaking && !recording)
        let loaded = media.loadImage(identifier: identifier, maxWidth: 120, maxHeight: 80, to: photo) { _ in calls += 1 }
        #expect(!loaded && !media.loadImageNow(identifier: identifier, maxWidth: 120, maxHeight: 80, to: photo))
        #expect(!media.copyOriginal(identifier: identifier, to: photo))
        #expect(!media.copyOriginalPrefix(identifier: identifier, maxLength: 32, to: photo))
        #expect(media.saveToLibrary(path: photo, mimeType: "image/jpeg", isVideo: false) == "Couldn't call MediaBridge.saveNow")
        let failure = assets.remux(source: "trip.mp4", headers: [:], destination: "clip.mp4", container: .mpeg4,
                                   start: 0, end: 3, audio: true, video: true, token: 9)
        #expect(failure == "Couldn't call AssetBridge.remux")
        let contact = PickedContact(identifier: "1", givenName: "Sam")
        let refused = apps.editContact(contact, mode: .insert) { _ in calls += 1 }
        #expect(!refused && calls == 0 && events.isEmpty && JNIDocuments.pending.isEmpty)
        #expect(!vm.pending && vm.frames == 0)

        vm.fault = .none
        vm.input = #"[{"id":"phone","type":"local"}]"#
        #expect(contacts.defaultContainerIdentifier() == "local")
        for status: Int32 in [0, 1, 2] {
            let token = JNIDocuments.nextToken
            let started = documents.printPDF(path: pdf, jobName: "Trip") { events.append($0) }
            try #require(started)
            vm.input = "Printer offline"
            result(jni.env, nil, token, status, activity.pointee.clazz)
            result(jni.env, nil, token, 0, nil)
        }
        #expect(events == [.completed, .cancelled, .failed("Printer offline")])
        var outcome: ContactEditOutcome?
        let edit = JNIDocuments.nextToken
        let started = apps.editContact(contact, mode: .insert) { outcome = $0 }
        try #require(started)
        vm.input = #"{"identifier":"2","givenName":"Sam"}"#
        result(jni.env, nil, edit, 0, activity.pointee.clazz)
        if case let .saved(updated)? = outcome {
            #expect(updated?.givenName == "Sam")
        } else { Issue.record("Contact result was lost") }
        let token = JNIDocuments.nextToken
        var permission: MediaPermissionGrant?
        let requested = media.requestPermission(.camera) { permission = $0 }
        try #require(requested)
        result(jni.env, nil, token, 0, nil)
        #expect(permission == .notGranted && JNIDocuments.pending.isEmpty)
        vm.input = ""
    }

    func locationCallbacks(_ vm: BridgeFixture, _ activity: UnsafeMutablePointer<ANativeActivity>, _ jni: JNI) throws {
        let service = try #require(JNILocation(activity: activity))
        let callback = try #require(vm.callbacks["nativeEvent"])
        func deliver(_ token: Int64, _ kind: Int32, _ payload: String?) {
            vm.input = payload ?? ""
            callback(jni.env, nil, token, kind, payload == nil ? nil : activity.pointee.clazz)
        }
        var fixes = [LocationFix]()
        var failures = [LocationFailure]()
        let token = JNILocation.nextToken
        let updates = try #require(service.startUpdates(quality: .balanced, distanceFilter: 20,
            onLocation: { fixes += $0 }, onError: { failures.append($0) }))
        deliver(token, 0, #"{"lat":12.5,"lon":-40.25,"time":5500,"acc":15}"#)
        deliver(token, 1, "denied")
        deliver(token, 1, nil)
        #expect(fixes.count == 1 && fixes.first?.timestamp == 5.5)
        #expect(failures == [.denied, .unavailable])
        let calls = vm.voidCalls
        updates.stop()
        updates.stop()
        deliver(token, 1, "denied")
        #expect(vm.voidCalls == calls + 1 && failures.count == 2)
        #expect(JNILocation.handlers.isEmpty)

        vm.fault = .frame
        let reverse = service.reverseGeocode(latitude: 12, longitude: -40, localeIdentifier: nil) { _ in Issue.record("Rejected request completed") }
        let forward = service.geocode(address: "Central", within: nil, localeIdentifier: nil) { _ in Issue.record("Rejected request completed") }
        #expect(reverse == nil && forward == nil && JNILocation.handlers.isEmpty)
        var crossings = [RegionEvent]()
        let region = JNILocation.nextToken
        let failed = service.startMonitoring(identifier: "depot", latitude: 12, longitude: -40, radius: 50) { crossings.append($0) }
        #expect(!failed)
        vm.fault = .none
        let started = service.startMonitoring(identifier: "depot", latitude: 12, longitude: -40, radius: 50) { crossings.append($0) }
        try #require(started)
        deliver(region, 5, #"{"id":"depot","entering":true}"#)
        deliver(region, 5, #"{"id":"depot","entering":false}"#)
        #expect(crossings == [.entered(identifier: "depot"), .exited(identifier: "depot")])
        service.stopMonitoring(identifier: "depot")
        // The production region listener is process-wide and normally outlives individual regions.
        JNILocation.handlers.removeValue(forKey: region)

        var response: LocationPermission?
        let permission = JNILocation.nextToken
        func askOnce() throws {
            let temporary = try #require(JNILocation(activity: activity))
            temporary.requestPermission(background: false) { response = $0 }
        }
        try askOnce()
        vm.intResult = 17
        deliver(permission, 2, nil)
        #expect(response == LocationPermission(access: .denied, isPrecise: false))
        #expect(JNILocation.handlers.isEmpty)
    }
}

private extension IsolatedServiceLifecycleTests {
    final class Events<Value: Sendable>: @unchecked Sendable {
        private let lock = NSLock()
        private var entries = [Value]()
        func append(_ value: Value) { lock.withLock { entries.append(value) } }
        var values: [Value] { lock.withLock { entries } }
    }

    func discoveryCallbacks(_ vm: BridgeFixture, _ activity: UnsafeMutablePointer<ANativeActivity>, _ jni: JNI) throws {
        let backend = try #require(JNIServiceDiscovery.shared(activity: activity))
        let response = try #require(vm.callbacks["nativeEvent"])
        let browse = Events<ServiceBrowseEvent>()
        let advertised = Events<ServiceRegistrationEvent>()
        let station = DiscoveredService(name: "Station", type: "_sample._tcp")
        vm.input = #"{"name":"Station","type":"_sample._tcp"}"#
        vm.captureListenerToken = true
        let browser = backend.browse(type: station.type, domain: nil) { browse.append($0) }
        let listener = try #require(vm.listenerToken)
        response(jni.env, nil, listener, 0, nil)
        response(jni.env, nil, listener, 1, activity.pointee.clazz)
        response(jni.env, nil, listener, 2, activity.pointee.clazz)
        response(jni.env, nil, listener, 3, nil)
        backend.stopBrowsing(browser)
        response(jni.env, nil, listener, 1, activity.pointee.clazz)
        let expected: [ServiceBrowseEvent] = [.started, .found(station), .lost(station), .failed(ServiceDiscoveryError.unknown.code)]
        #expect(browse.values == expected)

        vm.captureListenerToken = true
        let registration = backend.register(name: station.name, type: station.type, domain: nil, port: 1234,
                                            attributes: []) { advertised.append($0) }
        let publisher = try #require(vm.listenerToken)
        #expect(publisher != listener)
        response(jni.env, nil, publisher, 6, activity.pointee.clazz)
        response(jni.env, nil, publisher, 8, activity.pointee.clazz)
        backend.unregister(registration)
        response(jni.env, nil, publisher, 7, nil)
        #expect(advertised.values == [.registered(station), .unregistered(station)])
        vm.fault = .frame
        let failures = Events<ServiceDiscoveryError>()
        backend.resolve(station) { result in
            if case .failure(let error) = result { failures.append(error) }
        }
        #expect(failures.values == [.unknown])
        vm.fault = .none
    }
}

private extension IsolatedServiceLifecycleTests {
    func failedComposition(_ keyboard: JNITextInput, _ vm: BridgeFixture) throws {
        var key = KeyEventDetails(downTime: 1, eventTime: 1, action: 0, keyCode: 68, repeatCount: 0,
                                  metaState: 0, deviceId: 1, scanCode: 0, flags: 0, source: 0)
        vm.integers = [Int32(bitPattern: 0x8000_005E), 0, 97, 97, 98, 98]
        #expect(keyboard.characters(for: key).characters.isEmpty)
        key.keyCode = 29
        let before = vm.cleared
        vm.failComposition = true
        let text = keyboard.characters(for: key)
        vm.failComposition = false
        #expect(text.characters == "^a" && text.charactersIgnoringModifiers == "a")
        #expect(vm.cleared == before + 1 && !vm.pending)
        key.keyCode = 30
        #expect(keyboard.characters(for: key).characters == "b")
        #expect(vm.integers.isEmpty)
    }

    @MainActor func detachedServices(_ vm: BridgeFixture) async throws {
        try #require(JNI.vm == nil)
        var location: JNILocation?
        var slicing: JNINetworkSlicing?
        let permissions = Events<LocationPermission>()
        let fixes = Events<LocationFailure>()
        let outcomes = Events<Result<String, NetworkSliceFailure>>()
        let credentials = Events<CredentialServiceError>()
        func request(_ service: JNILocation) {
            service.requestPermission(background: true) { permissions.append($0) }
            service.requestLocation(quality: .balanced) { result in
                if case let .failure(error) = result { fixes.append(error) }
            }
        }
        try vm.withActivity { activity, jni in
            defer { JNIServices.activityDestroyed() }
            let object = try #require(activity.pointee.clazz)
            let context = ActivityContext(activity: object)
            try #require(context.sdkLevel == 35)
            let system = JNISystem(context)
            let before = vm.cleared
            vm.fault = .fields
            #expect(system.deviceColors() == nil)
            vm.fault = .none
            let after = vm.cleared
            #expect(after > before && !vm.pending)
            // A missing color resource is looked up just once for the process.
            #expect(system.deviceColors() == nil && vm.cleared == after)

            let detached = JNICredentials.shared(activity: activity, presentingOver: { nil })
            let provider = try #require(detached)
            provider.requestPassword { result in
                if case let .failure(error) = result { credentials.append(error) }
            }
            let service = try #require(JNILocation(activity: activity))
            location = service
            vm.rejectRequests = true
            request(service)
            vm.rejectRequests = false
            #expect(JNILocation.handlers.isEmpty)
            let network = try #require(JNINetworkSlicing.shared(activity: activity))
            slicing = network
            let result = try #require(vm.callbacks["nativeSliceResult"])
            vm.intResult = 3
            #expect(network.availableSlices() == Set([.lowLatency, .highBandwidth]))
            for status: Int32 in [0, 1, 2, 3, 4] {
                vm.sliceToken = nil
                network.activate(.lowLatency) { outcomes.append($0) }
                let token = try #require(vm.sliceToken)
                result(jni.env, nil, token, status, nil)
                result(jni.env, nil, token, 0, nil)
                network.deactivate()
            }
            // Queue a keyboard retry and withdraw the request before the next main-queue turn.
            vm.fault = .frame
            let keyboard = JNITextInput(context)
            vm.fault = .none
            vm.failBoolQueries = true
            #expect(keyboard.setKeyboardVisible(true))
            vm.failBoolQueries = false
            #expect(keyboard.setKeyboardVisible(false))
        }

        // Only process-lifetime object identities remain. No JNI table is installed while awaiting callbacks.
        try #require(JNI.current() == nil)
        let service = try #require(location)
        let network = try #require(slicing)
        request(service)
        #expect(network.availableSlices() == nil)
        network.activate(.highBandwidth) { outcomes.append($0) }
        let expected: [Result<String, NetworkSliceFailure>] = [
            .success(""), .failure(.unsupported), .failure(.unavailable),
            .failure(.notPermitted), .failure(.declined), .failure(.unavailable),
        ]
        #expect(outcomes.values == expected)
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { done.resume() }
        }
        let denied = LocationPermission(access: .denied, isPrecise: false)
        #expect(permissions.values == [denied, denied])
        #expect(fixes.values == [.denied, .unavailable])
        #expect(credentials.values == [.unavailable])
    }
}

private extension IsolatedServiceLifecycleTests {
    // Only the main queue reads the pointer. The owner waits for the queued requests
    // before leaving withActivity, and the process-wide service captures it weakly.
    final class Presenter: @unchecked Sendable {
        let activity: UnsafeMutablePointer<ANativeActivity>
        init(_ activity: UnsafeMutablePointer<ANativeActivity>) { self.activity = activity }
    }

    @MainActor func credentialFailures() async throws {
        try #require(JNI.vm == nil)
        let replies = Events<Result<PasswordCredential, CredentialServiceError>>()
        // The service always enqueues presentation on main. Give the synchronous
        // fixture its own worker so that main can handle requests within that scope.
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, any Error>) in
            DispatchQueue.global().async {
                done.resume(with: Result { try Self.performCredentialRequests(replies) })
            }
        }
        #expect(JNI.vm == nil)
        let expected: [Result<PasswordCredential, CredentialServiceError>] = [
            .failure(.failed("The password manager couldn't be asked.")),
            .failure(.failed("The password manager failed.")),
            .failure(.canceled), .failure(.noCredential), .failure(.unavailable),
            .failure(.failed("Account offline")),
        ]
        #expect(replies.values == expected)
    }

    static func performCredentialRequests(_ replies: Events<Result<PasswordCredential, CredentialServiceError>>) throws {
        let vm = BridgeFixture()
        try vm.withActivity { activity, jni in
            let presenter = Presenter(activity)
            defer { withExtendedLifetime(presenter) {} }
            let service = JNICredentials.shared(activity: activity, presentingOver: { [weak presenter] in
                presenter?.activity
            })
            let provider = try #require(service)
            let callback = try #require(vm.credentialResult)
            func request() {
                provider.requestPassword { replies.append($0) }
                // The queue is serial. The request's JNI call has returned before
                // the worker reads the token, changes faults or releases the table.
                DispatchQueue.main.sync {}
            }
            vm.fault = .frame
            request()
            try #require(vm.credentialToken == nil && vm.cleared == 1)
            vm.fault = .none
            for status: Int32 in [-1, 2, 3, 1, 99] {
                vm.credentialToken = nil
                request()
                let token = try #require(vm.credentialToken)
                vm.input = "Account offline"
                callback(jni.env, nil, token, status, status == 99 ? activity.pointee.clazz : nil, nil)
                // An already completed request must ignore a stale second response.
                callback(jni.env, nil, token, 0, activity.pointee.clazz, activity.pointee.clazz)
            }
            try #require(vm.frames == 0 && !vm.pending)
        }
    }
}
#endif
