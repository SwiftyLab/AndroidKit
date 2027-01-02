#if os(Android)
@_implementationOnly import CAndroidNDK
import Foundation

/// AES-GCM with a 256-bit key that's made in, and never leaves, the Android Keystore ("AndroidKeyStore", backed by the
/// device's TEE or StrongBox where it has one). It calls `java.security.KeyStore`, `javax.crypto.KeyGenerator`,
/// `KeyGenParameterSpec` and `javax.crypto.Cipher` through JNI, so it needs no Java code in the APK, and works on any
/// thread (a thread the VM doesn't know is attached for the call and detached after).
///
/// The key is made on the first `seal` and kept under `alias`. A sealed blob is a format byte, the IV's length and
/// the IV, then the ciphertext with its 16-byte tag.
public struct AndroidKeystoreCipher: KeychainCipher {
    /// The alias the default keychain's key has.
    public static let defaultAlias = "androidkit.keychain"

    /// The process's Java VM (a `JavaVM *`). Taken from the first activity when the app starts (and kept for the
    /// life of the process, as the VM is); set it to use the keychain in a process without a NativeActivity (it
    /// must be set before the first SecItem call there). Safe from any thread.
    public static var javaVM: UnsafeMutableRawPointer? {
        get {
            stateLock.lock()
            defer { stateLock.unlock() }
            if let customVM { return customVM }
            return auk_java_vm.map { UnsafeMutableRawPointer($0) }
        }
        set {
            stateLock.lock()
            customVM = newValue
            stateLock.unlock()
        }
    }
    private static let stateLock = NSLock()
    nonisolated(unsafe) private static var customVM: UnsafeMutableRawPointer?

    /// The app's private files directory (`Context.getFilesDir()`), copied from the first activity: nil before it
    /// starts.
    static var filesDirectory: String? {
        auk_internal_data_path.map { String(cString: $0) }
    }

    private static let format: UInt8 = 1

    public let alias: String

    public init(alias: String) { self.alias = alias }

    public func seal(_ plaintext: Data) throws -> Data {
        try JavaCall.run { jni in
            let key = try self.existingKey(jni) ?? self.generateKey(jni)
            let cipher = try self.cipher(jni)
            let cipherClass = try jni.findClass("javax/crypto/Cipher")
            try jni.callVoid(cipher, cipherClass, "init", "(ILjava/security/Key;)V", [jvalue(int: 1), jvalue(object: key)])
            let sealed = try jni.callObject(cipher, cipherClass, "doFinal", "([B)[B", [jvalue(object: jni.byteArray(plaintext))])
            let iv = try jni.callObject(cipher, cipherClass, "getIV", "()[B")
            let ivBytes = jni.data(iv)
            guard !ivBytes.isEmpty, ivBytes.count < 256 else { throw KeychainStorageError.writeFailed("Keystore gave no IV") }
            return Data([Self.format, UInt8(ivBytes.count)]) + ivBytes + jni.data(sealed)
        } failure: { .writeFailed($0.description) }
    }

    public func open(_ sealed: Data) throws -> Data {
        let bytes = [UInt8](sealed)
        guard bytes.count > 2, bytes[0] == Self.format, bytes.count > 2 + Int(bytes[1]) else {
            throw KeychainStorageError.undecryptable("not a sealed keychain")
        }
        let ivLength = Int(bytes[1])
        let iv = Data(bytes[2..<(2 + ivLength)])
        let ciphertext = Data(bytes[(2 + ivLength)...])
        // Only a key that's truly gone (getKey returns null) or a failed tag check means the blob can never be
        // opened, and the keychain may start over. Any other failure (the Keystore daemon, a provider) may pass, so
        // it's `unavailable` and the file is left alone.
        return try JavaCall.run { jni in
            guard let key = try self.existingKey(jni) else {
                throw KeychainStorageError.undecryptable("the Keystore has no key \(alias)")
            }
            let cipher = try self.cipher(jni)
            let cipherClass = try jni.findClass("javax/crypto/Cipher")
            let specClass = try jni.findClass("javax/crypto/spec/GCMParameterSpec")
            let spec = try jni.new(specClass, "(I[B)V", [jvalue(int: 128), jvalue(object: jni.byteArray(iv))])
            try jni.callVoid(cipher, cipherClass, "init", "(ILjava/security/Key;Ljava/security/spec/AlgorithmParameterSpec;)V",
                             [jvalue(int: 2), jvalue(object: key), jvalue(object: spec)])
            let opened = try jni.callObject(cipher, cipherClass, "doFinal", "([B)[B", [jvalue(object: jni.byteArray(ciphertext))])
            return jni.data(opened)
        } failure: { $0.isPermanent ? .undecryptable($0.description) : .unavailable($0.description) }
    }

    /// The key under `alias` (a local reference), or nil if the Keystore truly has none. Any failure to ask is
    /// `unavailable`: it must never look like a missing key, or the keychain would be thrown away (on open) or its
    /// key replaced (on seal).
    private func existingKey(_ jni: JavaCall) throws -> jobject? {
        do {
            let storeClass = try jni.findClass("java/security/KeyStore")
            let store = try jni.callStaticObject(storeClass, "getInstance", "(Ljava/lang/String;)Ljava/security/KeyStore;",
                                                 [jvalue(object: jni.string("AndroidKeyStore"))])
            try jni.callVoid(store, storeClass, "load", "(Ljava/security/KeyStore$LoadStoreParameter;)V", [jvalue(object: nil)])
            return try jni.callObjectOrNull(store, storeClass, "getKey", "(Ljava/lang/String;[C)Ljava/security/Key;",
                                            [jvalue(object: jni.string(alias)), jvalue(object: nil)])
        } catch let failure as JavaFailure {
            throw KeychainStorageError.unavailable("can't read the Keystore: \(failure.description)")
        }
    }

    /// Makes a new key under `alias` (a local reference). Only called when `existingKey` found none.
    private func generateKey(_ jni: JavaCall) throws -> jobject {
        let jalias = try jni.string(alias)
        let builderClass = try jni.findClass("android/security/keystore/KeyGenParameterSpec$Builder")
        let builderType = "Landroid/security/keystore/KeyGenParameterSpec$Builder;"
        // PURPOSE_ENCRYPT | PURPOSE_DECRYPT.
        var builder = try jni.new(builderClass, "(Ljava/lang/String;I)V", [jvalue(object: jalias), jvalue(int: 3)])
        builder = try jni.callObject(builder, builderClass, "setBlockModes", "([Ljava/lang/String;)" + builderType,
                                     [jvalue(object: jni.stringArray(["GCM"]))])
        builder = try jni.callObject(builder, builderClass, "setEncryptionPaddings", "([Ljava/lang/String;)" + builderType,
                                     [jvalue(object: jni.stringArray(["NoPadding"]))])
        builder = try jni.callObject(builder, builderClass, "setKeySize", "(I)" + builderType, [jvalue(int: 256)])
        let spec = try jni.callObject(builder, builderClass, "build", "()Landroid/security/keystore/KeyGenParameterSpec;")

        let generatorClass = try jni.findClass("javax/crypto/KeyGenerator")
        let generator = try jni.callStaticObject(generatorClass, "getInstance",
                                                 "(Ljava/lang/String;Ljava/lang/String;)Ljavax/crypto/KeyGenerator;",
                                                 [jvalue(object: jni.string("AES")), jvalue(object: jni.string("AndroidKeyStore"))])
        try jni.callVoid(generator, generatorClass, "init", "(Ljava/security/spec/AlgorithmParameterSpec;)V", [jvalue(object: spec)])
        return try jni.callObject(generator, generatorClass, "generateKey", "()Ljavax/crypto/SecretKey;")
    }

    private func cipher(_ jni: JavaCall) throws -> jobject {
        let cipherClass = try jni.findClass("javax/crypto/Cipher")
        return try jni.callStaticObject(cipherClass, "getInstance", "(Ljava/lang/String;)Ljavax/crypto/Cipher;",
                                        [jvalue(object: jni.string("AES/GCM/NoPadding"))])
    }
}

/// A Java exception or a missing class or method, with its description. `isPermanent` when the exception says the
/// data or key can never work (a failed GCM tag check, a key the Keystore invalidated for good);
/// `needsUserAuthentication` when a key bound to user authentication was used without a recent one.
struct JavaFailure: Error {
    let description: String
    var isPermanent = false
    var needsUserAuthentication = false
}

/// The JNI calls the cipher makes, on the calling thread's environment, inside one local reference frame.
struct JavaCall {
    let env: UnsafeMutablePointer<JNIEnv?>
    var fns: JNINativeInterface { env.pointee!.pointee }

    /// Runs `body` with the thread's environment (attaching the thread for the call if the VM doesn't know it).
    /// A Java failure becomes the error `failure` makes from its description; no VM is `unavailable`.
    static func run<T>(_ body: (JavaCall) throws -> T, failure: (JavaFailure) -> KeychainStorageError) throws -> T {
        guard let raw = AndroidKeystoreCipher.javaVM else {
            throw KeychainStorageError.unavailable("no Java VM (the activity hasn't started)")
        }
        let vm = raw.assumingMemoryBound(to: JavaVM?.self)
        guard let invoke = vm.pointee?.pointee else { throw KeychainStorageError.unavailable("no Java VM") }
        var envPointer: UnsafeMutableRawPointer?
        var attached = false
        if invoke.GetEnv(vm, &envPointer, JNI_VERSION_1_6) != JNI_OK || envPointer == nil {
            var newEnv: UnsafeMutablePointer<JNIEnv?>?
            guard invoke.AttachCurrentThread(vm, &newEnv, nil) == JNI_OK, let newEnv else {
                throw KeychainStorageError.unavailable("couldn't attach the thread to the Java VM")
            }
            envPointer = UnsafeMutableRawPointer(newEnv)
            attached = true
        }
        defer { if attached { _ = invoke.DetachCurrentThread(vm) } }
        let call = JavaCall(env: envPointer!.assumingMemoryBound(to: JNIEnv?.self))
        guard call.fns.PushLocalFrame(call.env, 64) == JNI_OK else {
            call.clearException()
            throw KeychainStorageError.unavailable("out of JNI local references")
        }
        defer { _ = call.fns.PopLocalFrame(call.env, nil) }
        do {
            return try body(call)
        } catch let error as JavaFailure {
            throw failure(error)
        }
    }

    // MARK: Exceptions

    /// Throws, clearing it, if a Java exception is pending.
    func check(_ what: @autoclosure () -> String) throws {
        guard fns.ExceptionCheck(env) != 0 else { return }
        var description = "an exception"
        var permanent = false
        var needsUser = false
        if let throwable = fns.ExceptionOccurred(env) {
            fns.ExceptionClear(env)
            description = describe(throwable) ?? description
            permanent = Self.permanentFailures.contains { isInstance(throwable, of: $0) }
            needsUser = isInstance(throwable, of: "android/security/keystore/UserNotAuthenticatedException")
            fns.DeleteLocalRef(env, throwable)
        }
        fns.ExceptionClear(env)
        throw JavaFailure(description: "\(what()) threw \(description)", isPermanent: permanent, needsUserAuthentication: needsUser)
    }

    /// The exceptions after which the sealed data can never be opened.
    private static let permanentFailures = [
        "javax/crypto/AEADBadTagException",
        "android/security/keystore/KeyPermanentlyInvalidatedException",
    ]

    private func isInstance(_ object: jobject, of className: String) -> Bool {
        guard let cls = fns.FindClass(env, className) else { clearException(); return false }
        defer { fns.DeleteLocalRef(env, cls) }
        return fns.IsInstanceOf(env, object, cls) != 0
    }

    func clearException() {
        if fns.ExceptionCheck(env) != 0 { fns.ExceptionClear(env) }
    }

    private func describe(_ object: jobject) -> String? {
        guard let cls = fns.GetObjectClass(env, object),
              let id = fns.GetMethodID(env, cls, "toString", "()Ljava/lang/String;") else { clearException(); return nil }
        let text = fns.CallObjectMethodA(env, object, id, nil)
        if fns.ExceptionCheck(env) != 0 { fns.ExceptionClear(env); return nil }
        guard let text else { return nil }
        let length = fns.GetStringLength(env, text)
        var units = [jchar](repeating: 0, count: Int(length))
        if length > 0 { fns.GetStringRegion(env, text, 0, length, &units) }
        clearException()
        return String(decoding: units, as: UTF16.self)
    }

    // MARK: Classes and calls

    func findClass(_ name: String) throws -> jclass {
        guard let cls = fns.FindClass(env, name) else {
            try check("FindClass(\(name))")
            throw JavaFailure(description: "no class \(name)")
        }
        return cls
    }

    private func method(_ cls: jclass, _ name: String, _ signature: String, isStatic: Bool) throws -> jmethodID {
        let id = isStatic ? fns.GetStaticMethodID(env, cls, name, signature) : fns.GetMethodID(env, cls, name, signature)
        guard let id else {
            try check("looking up \(name)\(signature)")
            throw JavaFailure(description: "no method \(name)\(signature)")
        }
        return id
    }

    func callVoid(_ object: jobject, _ cls: jclass, _ name: String, _ signature: String, _ args: [jvalue] = []) throws {
        let id = try method(cls, name, signature, isStatic: false)
        args.withUnsafeBufferPointer { fns.CallVoidMethodA(env, object, id, $0.baseAddress) }
        try check(name)
    }

    /// An object result; throws if the call threw or returned null.
    func callObject(_ object: jobject, _ cls: jclass, _ name: String, _ signature: String, _ args: [jvalue] = []) throws -> jobject {
        let id = try method(cls, name, signature, isStatic: false)
        let result = args.withUnsafeBufferPointer { fns.CallObjectMethodA(env, object, id, $0.baseAddress) }
        try check(name)
        guard let result else { throw JavaFailure(description: "\(name) returned null") }
        return result
    }

    /// An object result that may be null; throws only if the call threw.
    func callObjectOrNull(_ object: jobject, _ cls: jclass, _ name: String, _ signature: String, _ args: [jvalue] = []) throws -> jobject? {
        let id = try method(cls, name, signature, isStatic: false)
        let result = args.withUnsafeBufferPointer { fns.CallObjectMethodA(env, object, id, $0.baseAddress) }
        try check(name)
        return result
    }

    func callInt(_ object: jobject, _ cls: jclass, _ name: String, _ signature: String, _ args: [jvalue] = []) throws -> Int32 {
        let id = try method(cls, name, signature, isStatic: false)
        let result = args.withUnsafeBufferPointer { fns.CallIntMethodA(env, object, id, $0.baseAddress) }
        try check(name)
        return result
    }

    func callBool(_ object: jobject, _ cls: jclass, _ name: String, _ signature: String, _ args: [jvalue] = []) throws -> Bool {
        let id = try method(cls, name, signature, isStatic: false)
        let result = args.withUnsafeBufferPointer { fns.CallBooleanMethodA(env, object, id, $0.baseAddress) }
        try check(name)
        return result != 0
    }

    func arrayLength(_ array: jobject) -> Int32 { fns.GetArrayLength(env, array) }

    func element(_ array: jobject, _ index: Int32) -> jobject? {
        let item = fns.GetObjectArrayElement(env, array, index)
        clearException()
        return item
    }

    /// A Java string's text.
    func text(_ string: jobject) -> String {
        let length = fns.GetStringLength(env, string)
        var units = [jchar](repeating: 0, count: Int(length))
        if length > 0 { fns.GetStringRegion(env, string, 0, length, &units) }
        clearException()
        return String(decoding: units, as: UTF16.self)
    }

    func callStaticObject(_ cls: jclass, _ name: String, _ signature: String, _ args: [jvalue] = []) throws -> jobject {
        let id = try method(cls, name, signature, isStatic: true)
        let result = args.withUnsafeBufferPointer { fns.CallStaticObjectMethodA(env, cls, id, $0.baseAddress) }
        try check(name)
        guard let result else { throw JavaFailure(description: "\(name) returned null") }
        return result
    }

    func new(_ cls: jclass, _ signature: String, _ args: [jvalue]) throws -> jobject {
        let id = try method(cls, "<init>", signature, isStatic: false)
        let object = args.withUnsafeBufferPointer { fns.NewObjectA(env, cls, id, $0.baseAddress) }
        try check("new \(signature)")
        guard let object else { throw JavaFailure(description: "constructor returned null") }
        return object
    }

    // MARK: Values

    func string(_ value: String) throws -> jstring {
        var units = Array(value.utf16)
        let count = units.count
        if units.isEmpty { units = [0] }
        let made = units.withUnsafeBufferPointer { fns.NewString(env, $0.baseAddress, jsize(count)) }
        try check("NewString")
        guard let made else { throw JavaFailure(description: "NewString returned null") }
        return made
    }

    func stringArray(_ values: [String]) throws -> jobjectArray {
        let stringClass = try findClass("java/lang/String")
        guard let array = fns.NewObjectArray(env, jsize(values.count), stringClass, nil) else {
            try check("NewObjectArray")
            throw JavaFailure(description: "NewObjectArray returned null")
        }
        for (index, value) in values.enumerated() {
            let element = try string(value)
            fns.SetObjectArrayElement(env, array, jsize(index), element)
            try check("SetObjectArrayElement")
        }
        return array
    }

    func byteArray(_ data: Data) throws -> jbyteArray {
        guard let array = fns.NewByteArray(env, jsize(data.count)) else {
            try check("NewByteArray")
            throw JavaFailure(description: "NewByteArray returned null")
        }
        if !data.isEmpty {
            data.withUnsafeBytes { raw in
                fns.SetByteArrayRegion(env, array, 0, jsize(data.count), raw.bindMemory(to: jbyte.self).baseAddress)
            }
        }
        try check("SetByteArrayRegion")
        return array
    }

    func data(_ array: jobject) -> Data {
        let length = Int(fns.GetArrayLength(env, array))
        guard length > 0 else { return Data() }
        var bytes = [jbyte](repeating: 0, count: length)
        fns.GetByteArrayRegion(env, array, 0, jsize(length), &bytes)
        clearException()
        return bytes.withUnsafeBytes { Data($0) }
    }
}

extension jvalue {
    init(int value: Int32) { self.init(); i = value }
    init(object value: jobject?) { self.init(); l = value }
}
#endif
