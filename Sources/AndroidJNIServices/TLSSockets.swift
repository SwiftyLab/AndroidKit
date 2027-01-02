#if os(Android)
import Android
import CAndroidNDK
import Foundation
import UIKitPlatform

/// TLS for Network's connections: a `java.net.Socket` connected with a timeout, wrapped by the default
/// `SSLSocketFactory` (which checks the chain against the system's trusted roots and sends the host as SNI), its
/// handshake, and the default `HostnameVerifier` (which `SSLSocket` alone doesn't run). Only framework classes, so
/// it works with `hasCode="false"` too. Any thread: each attaches to the VM on first use.
public final class JNITLSService: TLSService, @unchecked Sendable {
    public static let shared = JNITLSService()

    private let lock = NSLock()
    private var loaded: IDs?
    private var failed = false

    /// The classes (global references) and method IDs, looked up once.
    struct IDs {
        let socket, inetSocketAddress, inetAddress, sslSocketFactory, sslSocket, https, verifier, input, output: jclass
        let unknownHost, connectRefused, timeout, noRoute, sslHandshake, peerUnverified: jclass
        let socketInit, socketConnect, socketClose, getInputStream, getOutputStream, getPort, getLocalPort, getInetAddress, getLocalAddress: jmethodID
        let addressInit, hostAddress, factoryDefault, createLayered, startHandshake, getSession, defaultVerifier, verify: jmethodID
        let read, write, flush, toString: jmethodID
    }

    private func ids(_ jni: JNI) -> IDs? {
        lock.withLock {
            if loaded == nil, !failed {
                loaded = Self.load(jni)
                failed = loaded == nil
            }
            return loaded
        }
    }

    private static func load(_ jni: JNI) -> IDs? {
        func cls(_ name: String) -> jclass? {
            guard let local = jni.fns.FindClass(jni.env, name) else { jni.check("FindClass(\(name))"); return nil }
            defer { jni.deleteLocalRef(local) }
            return jni.newGlobalRef(local)
        }
        func method(_ cls: jclass, _ name: String, _ signature: String, isStatic: Bool = false) -> jmethodID? {
            let id = isStatic ? jni.fns.GetStaticMethodID(jni.env, cls, name, signature) : jni.fns.GetMethodID(jni.env, cls, name, signature)
            if id == nil { jni.check("TLS: \(name)\(signature)") }
            return id
        }
        guard let socket = cls("java/net/Socket"), let inetSocketAddress = cls("java/net/InetSocketAddress"),
              let inetAddress = cls("java/net/InetAddress"), let sslSocketFactory = cls("javax/net/ssl/SSLSocketFactory"),
              let sslSocket = cls("javax/net/ssl/SSLSocket"), let https = cls("javax/net/ssl/HttpsURLConnection"),
              let verifier = cls("javax/net/ssl/HostnameVerifier"), let input = cls("java/io/InputStream"),
              let output = cls("java/io/OutputStream"), let object = cls("java/lang/Object"),
              let unknownHost = cls("java/net/UnknownHostException"), let connectRefused = cls("java/net/ConnectException"),
              let timeout = cls("java/net/SocketTimeoutException"), let noRoute = cls("java/net/NoRouteToHostException"),
              let sslHandshake = cls("javax/net/ssl/SSLHandshakeException"), let peerUnverified = cls("javax/net/ssl/SSLPeerUnverifiedException"),
              let socketInit = method(socket, "<init>", "()V"),
              let socketConnect = method(socket, "connect", "(Ljava/net/SocketAddress;I)V"),
              let socketClose = method(socket, "close", "()V"),
              let getInputStream = method(socket, "getInputStream", "()Ljava/io/InputStream;"),
              let getOutputStream = method(socket, "getOutputStream", "()Ljava/io/OutputStream;"),
              let getPort = method(socket, "getPort", "()I"), let getLocalPort = method(socket, "getLocalPort", "()I"),
              let getInetAddress = method(socket, "getInetAddress", "()Ljava/net/InetAddress;"),
              let getLocalAddress = method(socket, "getLocalAddress", "()Ljava/net/InetAddress;"),
              let addressInit = method(inetSocketAddress, "<init>", "(Ljava/lang/String;I)V"),
              let hostAddress = method(inetAddress, "getHostAddress", "()Ljava/lang/String;"),
              let factoryDefault = method(sslSocketFactory, "getDefault", "()Ljavax/net/SocketFactory;", isStatic: true),
              let createLayered = method(sslSocketFactory, "createSocket", "(Ljava/net/Socket;Ljava/lang/String;IZ)Ljava/net/Socket;"),
              let startHandshake = method(sslSocket, "startHandshake", "()V"),
              let getSession = method(sslSocket, "getSession", "()Ljavax/net/ssl/SSLSession;"),
              let defaultVerifier = method(https, "getDefaultHostnameVerifier", "()Ljavax/net/ssl/HostnameVerifier;", isStatic: true),
              let verify = method(verifier, "verify", "(Ljava/lang/String;Ljavax/net/ssl/SSLSession;)Z"),
              let read = method(input, "read", "([BII)I"), let write = method(output, "write", "([BII)V"),
              let flush = method(output, "flush", "()V"), let toString = method(object, "toString", "()Ljava/lang/String;")
        else {
            log(.error, "TLS: the framework's socket classes aren't reachable")
            return nil
        }
        return IDs(socket: socket, inetSocketAddress: inetSocketAddress, inetAddress: inetAddress, sslSocketFactory: sslSocketFactory,
                   sslSocket: sslSocket, https: https, verifier: verifier, input: input, output: output, unknownHost: unknownHost,
                   connectRefused: connectRefused, timeout: timeout, noRoute: noRoute, sslHandshake: sslHandshake,
                   peerUnverified: peerUnverified, socketInit: socketInit, socketConnect: socketConnect, socketClose: socketClose,
                   getInputStream: getInputStream, getOutputStream: getOutputStream, getPort: getPort, getLocalPort: getLocalPort,
                   getInetAddress: getInetAddress, getLocalAddress: getLocalAddress, addressInit: addressInit, hostAddress: hostAddress,
                   factoryDefault: factoryDefault, createLayered: createLayered, startHandshake: startHandshake, getSession: getSession,
                   defaultVerifier: defaultVerifier, verify: verify, read: read, write: write, flush: flush, toString: toString)
    }

    /// The pending exception as a stream error, cleared; nil when there's none.
    static func takeError(_ jni: JNI, _ ids: IDs, _ context: String) -> TLSStreamError? {
        guard jni.fns.ExceptionCheck(jni.env) != 0 else { return nil }
        let throwable = jni.fns.ExceptionOccurred(jni.env)
        jni.fns.ExceptionClear(jni.env)
        guard let throwable else { return TLSStreamError(.io, context) }
        defer { jni.deleteLocalRef(throwable) }
        let text = jni.fns.CallObjectMethodA(jni.env, throwable, ids.toString, nil)
        if jni.fns.ExceptionCheck(jni.env) != 0 { jni.fns.ExceptionClear(jni.env) }
        let message = jni.string(text) ?? context
        jni.deleteLocalRef(text)
        func isA(_ cls: jclass) -> Bool { jni.fns.IsInstanceOf(jni.env, throwable, cls) != 0 }
        let kind: TLSStreamError.Kind
        if isA(ids.unknownHost) { kind = .unknownHost }
        else if isA(ids.timeout) { kind = .timedOut }
        else if isA(ids.noRoute) { kind = .unreachable }
        else if isA(ids.connectRefused) { kind = message.contains("ENETUNREACH") || message.contains("EHOSTUNREACH") ? .unreachable : .refused }
        else if isA(ids.peerUnverified) { kind = .certificate }
        else if isA(ids.sslHandshake) {
            kind = message.contains("CertPath") || message.contains("Trust anchor") || message.lowercased().contains("certificate") ? .certificate : .handshake
        } else { kind = .io }
        return TLSStreamError(kind, message)
    }

    public func open(host: String, port: UInt16, timeout: Int) throws(TLSStreamError) -> any TLSStream {
        guard let jni = JNI.current(), let ids = ids(jni) else { throw TLSStreamError(.handshake, "No Java VM for TLS") }
        let result = jni.withLocalFrame(capacity: 32) { () -> Result<TLSSocketStream, TLSStreamError>? in
            func fail(_ context: String) -> Result<TLSSocketStream, TLSStreamError> {
                .failure(Self.takeError(jni, ids, context) ?? TLSStreamError(.io, context))
            }
            guard let plain = jni.fns.NewObjectA(jni.env, ids.socket, ids.socketInit, nil), jni.fns.ExceptionCheck(jni.env) == 0 else { return fail("new Socket") }
            guard let name = jni.string(host) else { return fail("host") }
            let addressArgs = [jvalue(object: name), jvalue(int: Int32(port))]
            guard let address = addressArgs.withUnsafeBufferPointer({ jni.fns.NewObjectA(jni.env, ids.inetSocketAddress, ids.addressInit, $0.baseAddress) }),
                  jni.fns.ExceptionCheck(jni.env) == 0 else { return fail("resolve") }
            let connectArgs = [jvalue(object: address), jvalue(int: Int32(clamping: timeout * 1000))]
            connectArgs.withUnsafeBufferPointer { jni.fns.CallVoidMethodA(jni.env, plain, ids.socketConnect, $0.baseAddress) }
            if jni.fns.ExceptionCheck(jni.env) != 0 { return fail("connect") }
            guard let factory = jni.fns.CallStaticObjectMethodA(jni.env, ids.sslSocketFactory, ids.factoryDefault, nil) else { return fail("factory") }
            var autoClose = jvalue()
            autoClose.z = 1
            let layerArgs = [jvalue(object: plain), jvalue(object: name), jvalue(int: Int32(port)), autoClose]
            guard let secure = layerArgs.withUnsafeBufferPointer({ jni.fns.CallObjectMethodA(jni.env, factory, ids.createLayered, $0.baseAddress) }),
                  jni.fns.ExceptionCheck(jni.env) == 0 else {
                jni.fns.CallVoidMethodA(jni.env, plain, ids.socketClose, nil)
                return fail("createSocket")
            }
            func closeSecure() {
                jni.fns.CallVoidMethodA(jni.env, secure, ids.socketClose, nil)
                if jni.fns.ExceptionCheck(jni.env) != 0 { jni.fns.ExceptionClear(jni.env) }
            }
            jni.fns.CallVoidMethodA(jni.env, secure, ids.startHandshake, nil)
            if let error = Self.takeError(jni, ids, "handshake") { closeSecure(); return .failure(error) }
            guard let session = jni.fns.CallObjectMethodA(jni.env, secure, ids.getSession, nil),
                  let verifier = jni.fns.CallStaticObjectMethodA(jni.env, ids.https, ids.defaultVerifier, nil) else { closeSecure(); return fail("session") }
            let verifyArgs = [jvalue(object: name), jvalue(object: session)]
            let verified = verifyArgs.withUnsafeBufferPointer { jni.fns.CallBooleanMethodA(jni.env, verifier, ids.verify, $0.baseAddress) }
            if jni.fns.ExceptionCheck(jni.env) != 0 || verified == 0 {
                jni.fns.ExceptionClear(jni.env)
                closeSecure()
                return .failure(TLSStreamError(.certificate, "The certificate isn't for \(host)"))
            }
            guard let input = jni.fns.CallObjectMethodA(jni.env, secure, ids.getInputStream, nil),
                  let output = jni.fns.CallObjectMethodA(jni.env, secure, ids.getOutputStream, nil) else { closeSecure(); return fail("streams") }
            func describe(_ getter: jmethodID, _ portGetter: jmethodID) -> (String, UInt16)? {
                guard let inet = jni.fns.CallObjectMethodA(jni.env, secure, getter, nil) else { jni.fns.ExceptionClear(jni.env); return nil }
                let text = jni.string(jni.fns.CallObjectMethodA(jni.env, inet, ids.hostAddress, nil))
                let number = jni.fns.CallIntMethodA(jni.env, secure, portGetter, nil)
                if jni.fns.ExceptionCheck(jni.env) != 0 { jni.fns.ExceptionClear(jni.env); return nil }
                return text.map { ($0, UInt16(clamping: number)) }
            }
            let local = describe(ids.getLocalAddress, ids.getLocalPort)
            let remote = describe(ids.getInetAddress, ids.getPort)
            guard let socketRef = jni.newGlobalRef(secure), let inputRef = jni.newGlobalRef(input), let outputRef = jni.newGlobalRef(output) else {
                closeSecure()
                return .failure(TLSStreamError(.io, "global references"))
            }
            return .success(TLSSocketStream(ids: ids, socket: socketRef, input: inputRef, output: outputRef, local: local, remote: remote))
        }
        switch result {
        case .success(let stream)?: return stream
        case .failure(let error)?: throw error
        case nil: throw TLSStreamError(.io, "JNI frame")
        }
    }
}

/// An open `SSLSocket`'s streams.
final class TLSSocketStream: TLSStream, @unchecked Sendable {
    private let ids: JNITLSService.IDs
    private let socket: jobject
    private let input: jobject
    private let output: jobject
    private let lock = NSLock()
    private var closed = false
    let localAddress: (host: String, port: UInt16)?
    let remoteAddress: (host: String, port: UInt16)?

    init(ids: JNITLSService.IDs, socket: jobject, input: jobject, output: jobject, local: (String, UInt16)?, remote: (String, UInt16)?) {
        self.ids = ids
        self.socket = socket
        self.input = input
        self.output = output
        localAddress = local.map { (host: $0.0, port: $0.1) }
        remoteAddress = remote.map { (host: $0.0, port: $0.1) }
    }

    deinit {
        close()
        guard let jni = JNI.current() else { return }
        for ref in [socket, input, output] { jni.fns.DeleteGlobalRef(jni.env, ref) }
    }

    private var isClosed: Bool { lock.withLock { closed } }

    func read(maximum: Int) throws(TLSStreamError) -> [UInt8]? {
        guard let jni = JNI.current() else { throw TLSStreamError(.io, "No Java VM") }
        let count = Int32(clamping: max(1, min(maximum, 65_536)))
        let result = jni.withLocalFrame(capacity: 4) { () -> Result<[UInt8]?, TLSStreamError>? in
            guard let array = jni.fns.NewByteArray(jni.env, count) else { return .failure(TLSStreamError(.io, "NewByteArray")) }
            let args = [jvalue(object: array), jvalue(int: 0), jvalue(int: count)]
            let read = args.withUnsafeBufferPointer { jni.fns.CallIntMethodA(jni.env, input, ids.read, $0.baseAddress) }
            if let error = JNITLSService.takeError(jni, ids, "read") {
                return isClosed ? .success(nil) : .failure(error)
            }
            guard read > 0 else { return .success(nil) }
            var bytes = [UInt8](repeating: 0, count: Int(read))
            bytes.withUnsafeMutableBufferPointer { buffer in
                buffer.baseAddress!.withMemoryRebound(to: jbyte.self, capacity: Int(read)) { jni.fns.GetByteArrayRegion(jni.env, array, 0, read, $0) }
            }
            return .success(bytes)
        }
        switch result {
        case .success(let bytes)?: return bytes
        case .failure(let error)?: throw error
        case nil: throw TLSStreamError(.io, "JNI frame")
        }
    }

    func write(_ bytes: [UInt8]) throws(TLSStreamError) {
        guard !bytes.isEmpty else { return }
        guard let jni = JNI.current() else { throw TLSStreamError(.io, "No Java VM") }
        let error = jni.withLocalFrame(capacity: 4) { () -> TLSStreamError? in
            let count = Int32(clamping: bytes.count)
            guard let array = jni.fns.NewByteArray(jni.env, count) else { return TLSStreamError(.io, "NewByteArray") }
            bytes.withUnsafeBufferPointer { buffer in
                buffer.baseAddress!.withMemoryRebound(to: jbyte.self, capacity: bytes.count) { jni.fns.SetByteArrayRegion(jni.env, array, 0, count, $0) }
            }
            let args = [jvalue(object: array), jvalue(int: 0), jvalue(int: count)]
            args.withUnsafeBufferPointer { jni.fns.CallVoidMethodA(jni.env, output, ids.write, $0.baseAddress) }
            if let error = JNITLSService.takeError(jni, ids, "write") { return error }
            jni.fns.CallVoidMethodA(jni.env, output, ids.flush, nil)
            return JNITLSService.takeError(jni, ids, "flush")
        }
        if let error { throw error }
    }

    func close() {
        let first = lock.withLock { () -> Bool in
            defer { closed = true }
            return !closed
        }
        guard first, let jni = JNI.current() else { return }
        jni.fns.CallVoidMethodA(jni.env, socket, ids.socketClose, nil)
        if jni.fns.ExceptionCheck(jni.env) != 0 { jni.fns.ExceptionClear(jni.env) }
    }
}
#endif
