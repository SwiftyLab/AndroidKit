#if os(Android)
import CAndroidNDK
import Foundation
@testable import Security
import Testing

// A thread-local stand-in for a pending exception when JNI cannot return the throwable.
// All handles and the exception flag are scoped to this synchronous test.
private func pendingException(_ env: UnsafeMutablePointer<JNIEnv?>?) -> UnsafeMutablePointer<UInt8>? {
    env?.pointee?.pointee.reserved0?.assumingMemoryBound(to: UInt8.self)
}

@Suite struct JavaErrorBoundaryTests {
    @Test func failuresNameTheOperationAndClearTheExceptionBeforeReusingTheEnvironment() {
        var pending: UInt8 = 0
        withUnsafeMutablePointer(to: &pending) { flag in
            var functions = JNINativeInterface()
            functions.reserved0 = UnsafeMutableRawPointer(flag)
            functions.ExceptionCheck = { pendingException($0)?.pointee ?? 0 }
            functions.ExceptionOccurred = { _ in nil }
            functions.ExceptionClear = { pendingException($0)?.pointee = 0 }
            functions.FindClass = { env, name in
                if let name, String(cString: name) == "java/lang/String" { return UnsafeMutableRawPointer(env) }
                pendingException(env)?.pointee = 1
                return nil
            }
            functions.GetMethodID = { env, _, name, _ in
                if let name, String(cString: name) == "missing" {
                    pendingException(env)?.pointee = 1
                    return nil
                }
                return OpaquePointer(env)
            }
            functions.GetStaticMethodID = { env, _, _, _ in OpaquePointer(env) }
            functions.CallObjectMethodA = { env, _, _, _ in pendingException(env)?.pointee = 1; return nil }
            functions.CallStaticObjectMethodA = { env, _, _, _ in pendingException(env)?.pointee = 1; return nil }
            functions.CallIntMethodA = { env, _, _, _ in pendingException(env)?.pointee = 1; return 0 }
            functions.CallBooleanMethodA = { env, _, _, _ in pendingException(env)?.pointee = 1; return 0 }
            functions.CallVoidMethodA = { env, _, _, _ in pendingException(env)?.pointee = 1 }
            functions.NewObjectA = { env, _, _, _ in pendingException(env)?.pointee = 1; return nil }
            functions.NewString = { env, _, length in
                if length > 0 { return UnsafeMutableRawPointer(env) }
                pendingException(env)?.pointee = 1
                return nil
            }
            functions.NewObjectArray = { env, count, _, _ in
                if count > 0 { return UnsafeMutableRawPointer(env) }
                pendingException(env)?.pointee = 1
                return nil
            }
            functions.SetObjectArrayElement = { env, _, _, _ in pendingException(env)?.pointee = 1 }
            functions.NewByteArray = { env, count in
                if count > 0 { return UnsafeMutableRawPointer(env) }
                pendingException(env)?.pointee = 1
                return nil
            }
            functions.SetByteArrayRegion = { env, _, _, _, _ in pendingException(env)?.pointee = 1 }
            withUnsafePointer(to: &functions) { table in
                var environment: JNIEnv? = table
                withUnsafeMutablePointer(to: &environment) { env in
                    let call = JavaCall(env: env)
                    let handle = UnsafeMutableRawPointer(env)
                    func fails(_ operation: String, _ body: () throws -> Void) {
                        do {
                            try body()
                            Issue.record("Expected Java failure in \(operation)")
                        } catch let failure as JavaFailure {
                            #expect(!failure.isPermanent)
                        } catch {
                            Issue.record("Unexpected error in \(operation): \(error)")
                        }
                        #expect(flag.pointee == 0)
                    }
                    fails("FindClass(test/Absent)") { _ = try call.findClass("test/Absent") }
                    fails("looking up missing()V") { try call.callVoid(handle, handle, "missing", "()V") }
                    fails("refresh") { try call.callVoid(handle, handle, "refresh", "()V") }
                    fails("entry") { _ = try call.callObject(handle, handle, "entry", "()Ljava/lang/String;") }
                    fails("lookup") { _ = try call.callObjectOrNull(handle, handle, "lookup", "()Ljava/lang/String;") }
                    fails("count") { _ = try call.callInt(handle, handle, "count", "()I") }
                    fails("ready") { _ = try call.callBool(handle, handle, "ready", "()Z") }
                    fails("create") { _ = try call.callStaticObject(handle, "create", "()Ljava/lang/Object;") }
                    fails("new ()V") { _ = try call.new(handle, "()V", []) }
                    fails("NewString") { _ = try call.string("") }
                    fails("NewObjectArray") { _ = try call.stringArray([]) }
                    fails("SetObjectArrayElement") { _ = try call.stringArray(["item"]) }
                    fails("NewByteArray") { _ = try call.byteArray(Data()) }
                    fails("SetByteArrayRegion") { _ = try call.byteArray(Data([1, 2])) }
                    let recovered = try? call.string("ok")
                    #expect(recovered == handle)
                }
            }
        }
    }
}
#endif
