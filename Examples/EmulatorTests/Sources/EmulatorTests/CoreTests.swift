import AVFoundation
import AVKit
import Combine
import CommonCrypto
import Compression
import CoreImage
import CoreMedia
import CryptoKit
import Foundation
import GLKit
import Network
import OSLog
import ObjectiveC
import OpenGLES
import Photos
import PhotosUI
import SafariServices
import Security
import UIKit
import os
import zlib

@MainActor func testCore() async throws {
    try testLogging()
    try testNotifications()
    try testData()
    try testKeychain()
    try testRendering()
    try await testMedia()
    try testSystemControllers()

    // Exercise the initial ConnectivityManager callback even when the emulator is offline.
    let monitor = NWPathMonitor(prohibitedInterfaceTypes: [.wifi, .cellular, .wiredEthernet, .loopback, .other])
    var paths = monitor.makeAsyncIterator()
    let path = await paths.next()
    try check("Network", path?.status == .unsatisfied && path?.availableInterfaces.isEmpty == true)
}

private func testLogging() throws {
    let logger = Logger(subsystem: "EmulatorTests", category: "storage")
    logger.notice("Loaded \(7) items")
    let entries = try OSLogStore(scope: .currentProcessIdentifier).getEntries()
    try check("OSLog", entries.contains { entry in
        guard let log = entry as? OSLogEntryLog else { return false }
        return log.category == "storage" && log.composedMessage == "Loaded 7 items"
    })

    var lock = os_unfair_lock()
    let exclusive = withUnsafeMutablePointer(to: &lock) { pointer in
        guard os_unfair_lock_trylock(pointer) else { return false }
        defer { os_unfair_lock_unlock(pointer) }
        return !os_unfair_lock_trylock(pointer)
    }
    try check("os", exclusive)
}

@SelectorTarget
private final class Counter {
    var total = 0
    func add(_ note: Notification) { total += note.object as? Int ?? 0 }
}

private func testNotifications() throws {
    let center = NotificationCenter()
    let name = Notification.Name("tickets")
    let counter = Counter()
    center.addObserver(counter, selector: #Selector(counter.add(_:)), name: name, object: nil)
    var counts: [Int] = []
    let subscription = center.publisher(for: name)
        .compactMap { $0.object as? Int }
        .removeDuplicates()
        .sink { counts.append($0) }
    for count in [2, 2, 3] { center.post(name: name, object: count) }
    center.removeObserver(counter)
    subscription.cancel()
    center.post(name: name, object: 4)
    try check("ObjectiveC", counter.total == 7)
    try check("Combine", counts == [2, 3])
}

private func testData() throws {
    let input = Array("123456789".utf8)
    try check("zlib", crc32(0, input, uInt(input.count)) == 0xcbf43926)
    let text = Array(String(repeating: "repeat ", count: 64).utf8)
    var packed = [UInt8](repeating: 0, count: text.count)
    var unpacked = packed
    let size = compression_encode_buffer(&packed, packed.count, text, text.count, nil, COMPRESSION_ZLIB)
    let count = compression_decode_buffer(&unpacked, unpacked.count, packed, size, nil, COMPRESSION_ZLIB)
    try check("Compression", size > 0 && size < text.count && count == text.count && unpacked == text)


    let data = Data(input)
    let key = SymmetricKey(size: .bits256)
    let box = try AES.GCM.seal(data, using: key)
    try check("CryptoKit", try AES.GCM.open(box, using: key) == data)
    var digest = [UInt8](repeating: 0, count: Int(CC_SHA256_DIGEST_LENGTH))
    _ = CC_SHA256(input, CC_LONG(input.count), &digest)
    try check("CommonCrypto", digest == Array(SHA256.hash(data: data)))
}

private func testKeychain() throws {
    let query: [String: Any] = [
        kSecClass: kSecClassGenericPassword, kSecAttrService: "EmulatorTests", kSecAttrAccount: "draft",
    ]
    _ = SecItemDelete(query)
    let value = Data("two places".utf8)
    var item = query
    item[kSecValueData] = value
    let added = SecItemAdd(item, nil)
    var lookup = query
    lookup[kSecReturnData] = true
    var result: Security.CFTypeRef?
    let found = SecItemCopyMatching(lookup, &result)
    let deleted = SecItemDelete(query)
    try check("Security", added == errSecSuccess && found == errSecSuccess && result as? Data == value
              && deleted == errSecSuccess && SecItemCopyMatching(query, nil) == errSecItemNotFound)

    // The command-line test process has no Java VM. Exercise both Keystore paths inside the activity.
    let parameters: Security.CFDictionary = [
        kSecAttrKeyType: kSecAttrKeyTypeECSECPrimeRandom, kSecAttrKeySizeInBits: 256,
        kSecAttrTokenID: kSecAttrTokenIDSecureEnclave,
    ]
    let algorithm = SecKeyAlgorithm.ecdsaSignatureMessageX962SHA256
    guard let key = SecKeyCreateRandomKey(parameters, nil), let publicKey = SecKeyCopyPublicKey(key),
          let signature = SecKeyCreateSignature(key, algorithm, value as NSData, nil) else {
        throw CheckFailure(module: "Security.Keystore")
    }
    try check("Security.Keystore", SecKeyCopyExternalRepresentation(key, nil) == nil
              && SecKeyVerifySignature(publicKey, algorithm, value as NSData, signature, nil))
    try testKeystoreReferences(value)
    try stageRestartKey()
    var items: Security.CFArray?
    let status = SecPKCS12Import(Data([0x30, 0]) as NSData, [kSecImportExportPassphrase: "x"], &items)
    try check("Security.PKCS12", status == errSecDecode && items == nil)
}

private let restartTag = Data("test.restart".utf8)

private func stageRestartKey() throws {
    let attributes: Security.CFDictionary = [
        kSecAttrKeyType: kSecAttrKeyTypeECSECPrimeRandom, kSecAttrTokenID: kSecAttrTokenIDSecureEnclave,
        kSecAttrApplicationTag: restartTag, kSecAttrIsPermanent: true,
    ]
    guard let key = SecKeyCreateRandomKey(attributes, nil), let publicKey = SecKeyCopyPublicKey(key),
          let bytes = SecKeyCopyExternalRepresentation(publicKey, nil) else {
        throw CheckFailure(module: "Security.PermanentKey")
    }
    let status = SecItemAdd([
        kSecClass: kSecClassGenericPassword, kSecAttrService: "tests.restart",
        kSecAttrAccount: "verification", kSecValueData: bytes,
    ], nil)
    try check("Security.PermanentKey", status == errSecSuccess)
}

// The host force-stops the first process. Reading both items now requires reopening the encrypted database.
func testRestoredKeys() throws {
    let password: Security.CFDictionary = [
        kSecClass: kSecClassGenericPassword, kSecAttrService: "tests.restart", kSecReturnData: true,
    ]
    let tag: Security.CFDictionary = [
        kSecClass: kSecClassKey, kSecAttrApplicationTag: restartTag, kSecReturnRef: true,
    ]
    var bytes: Security.CFTypeRef?
    var reference: Security.CFTypeRef?
    let algorithm = SecKeyAlgorithm.ecdsaSignatureMessageX962SHA256
    guard SecItemCopyMatching(password, &bytes) == errSecSuccess, let data = bytes as? NSData,
          let verifier = SecKeyCreateWithData(data, [
              kSecAttrKeyType: kSecAttrKeyTypeECSECPrimeRandom, kSecAttrKeyClass: kSecAttrKeyClassPublic,
          ], nil),
          SecItemCopyMatching(tag, &reference) == errSecSuccess, let key = reference as? SecKey,
          let signature = SecKeyCreateSignature(key, algorithm, restartTag as NSData, nil) else {
        throw CheckFailure(module: "Security.Restore")
    }
    try check("Security.Restore", SecKeyVerifySignature(verifier, algorithm, restartTag as NSData, signature, nil))
    try check("Security.Remove", SecItemDelete(tag) == errSecSuccess && SecItemDelete(password) == errSecSuccess
              && SecItemCopyMatching(tag, nil) == errSecItemNotFound && SecItemCopyMatching(password, nil) == errSecItemNotFound)
    try testKeystoreReferences(restartTag)
}

// Keep just the test app's opaque references so repeated test runs reuse its Android Keystore keys.
private func testKeystoreReferences(_ message: Data) throws {
    let defaults = UserDefaults.standard
    let signID = "tests.compactSigningReference"
    let agreementID = "tests.agreementReference"
    typealias SigningKey = SecureEnclave.P256.Signing.PrivateKey
    typealias AgreementKey = SecureEnclave.P256.KeyAgreement.PrivateKey
    let signer = try defaults.data(forKey: signID).map { try SigningKey(dataRepresentation: $0) }
        ?? SigningKey(compactRepresentable: true)
    defaults.set(signer.dataRepresentation, forKey: signID)
    let restored = try SigningKey(dataRepresentation: signer.dataRepresentation)
    try check("CryptoKit.CompactReference", signer.publicKey.compactRepresentation != nil
              && signer.publicKey.compactRepresentation == restored.publicKey.compactRepresentation)
    let signature = try restored.signature(for: message)
    try check("CryptoKit.Signing", signer.publicKey.isValidSignature(signature, for: message))

    let agreement = try defaults.data(forKey: agreementID).map { try AgreementKey(dataRepresentation: $0) }
        ?? AgreementKey(compactRepresentable: false)
    defaults.set(agreement.dataRepresentation, forKey: agreementID)
    let reopened = try AgreementKey(dataRepresentation: agreement.dataRepresentation)
    let peer = P256.KeyAgreement.PrivateKey()
    let localSecret = try reopened.sharedSecretFromKeyAgreement(with: peer.publicKey)
    let peerSecret = try peer.sharedSecretFromKeyAgreement(with: agreement.publicKey)
    try check("CryptoKit.KeyAgreement", localSecret == peerSecret)
}

@MainActor func recoverySurface(in bounds: CGRect) throws -> GLKView {
    guard let context = EAGLContext(api: .openGLES3) else { throw CheckFailure(module: "GLKit surface") }
    let panel = ColorView(frame: bounds.insetBy(dx: 100, dy: 200), context: context)
    panel.isUserInteractionEnabled = false
    panel.drawableMultisample = .multisample4X
    panel.drawableDepthFormat = .format24
    panel.drawableStencilFormat = .format8
    return panel
}

// A host can withdraw its window between the visibility check and the
// placement calculation. The panel should keep the main display scale.
@MainActor func testSurfaceTransfer(_ panel: GLKView) throws {
    guard let panel = panel as? ColorView else { throw CheckFailure(module: "Panel type") }
    panel.waitingForTransfer = true
    panel.layoutSubviews()
    try check("Panel window transfer", panel.transferred && panel.window != nil)
}

private final class ColorView: GLKView {
    var waitingForTransfer = false
    var transferred = false
    private var withdrawing = false

    override var alpha: CGFloat {
        get {
            if waitingForTransfer {
                waitingForTransfer = false
                withdrawing = true
            }
            return super.alpha
        }
        set { super.alpha = newValue }
    }

    override var window: UIWindow? {
        if withdrawing {
            withdrawing = false
            transferred = true
            return nil
        }
        return super.window
    }

    override func draw(_ rect: CGRect) {
        #if os(Android)
        glClearColor(1, 0, 0, 1)
        glClear(GLbitfield(GL_COLOR_BUFFER_BIT))
        #endif
    }
}

@MainActor private func testRendering() throws {
    let previous = EAGLContext.current()
    defer { EAGLContext.setCurrent(previous) }
    guard let context = EAGLContext(api: .openGLES3) else { throw CheckFailure(module: "OpenGLES") }
    try check("OpenGLES", EAGLContext.setCurrent(context) && EAGLContext.current() === context)
    // Read back the offscreen framebuffer, then pass those same pixels through Core Image.
    let view = ColorView(frame: CGRect(x: 0, y: 0, width: 8, height: 4), context: context)
    guard let image = view.snapshot.cgImage else { throw CheckFailure(module: "GLKit") }
    try check("GLKit", image.width == view.drawableWidth && image.height == view.drawableHeight
              && image.bitmap.pixels.prefix(4) == [255, 0, 0, 255])
    let inverted = CIImage(cgImage: image).applyingFilter("CIColorInvert")
    let output = CIContext().createCGImage(inverted, from: inverted.extent)
    try check("CoreImage", output?.bitmap.pixels.prefix(4) == [0, 255, 255, 255])
    #if os(Android)
    let target = GLenum(GL_TEXTURE_2D)
    var texture: GLuint = 0
    glGenTextures(1, &texture)
    defer { glDeleteTextures(1, &texture) }
    glBindTexture(target, texture)
    glTexImage2D(target, 0, GL_RGBA, 1, 2, 0, GLenum(GL_RGBA), GLenum(GL_UNSIGNED_BYTE), nil)
    glBindTexture(target, 0)
    let renderer = CIContext(eaglContext: context)
    let destination = CIRenderDestination(glTexture: texture, target: target, width: 1, height: 2)
    let size = CGSize(width: 1, height: 2)
    let rows: [UInt8] = [255, 0, 0, 255, 0, 0, 255, 255]
    let stripes = CIImage(bitmapData: Data(rows), bytesPerRow: 4, size: size, format: .RGBA8, colorSpace: nil)
    _ = try renderer.startTask(toRender: stripes, to: destination)
    for flip in [false, true] {
        let read = CIImage(texture: texture, size: size, flipped: flip, colorSpace: nil)
        let pixels = renderer.createCGImage(read, from: read.extent)?.bitmap.pixels
        let expected = flip ? Array(rows.suffix(4) + rows.prefix(4)) : rows
        try check("Texture rows flipped=\(flip)", pixels.map { Array($0.prefix(8)) } == expected)
    }
    _ = try renderer.startTask(toClear: destination)
    let blank = CIImage(texture: texture, size: size, flipped: false, colorSpace: nil)
    try check("Cleared texture", renderer.createCGImage(blank, from: blank.extent)?.bitmap.pixels.prefix(8)
              == [0, 0, 0, 0, 0, 0, 0, 0])
    #endif
}

@MainActor private func testMedia() async throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("silence.wav")
    defer { try? FileManager.default.removeItem(at: url) }
    let file = try AVAudioFile(forWriting: url, settings: [
        AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 8000.0,
        AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16,
    ])
    guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 4000) else {
        throw CheckFailure(module: "AVFoundation")
    }
    buffer.frameLength = buffer.frameCapacity
    try file.write(from: buffer)
    file.close()

    // Android's MediaPlayer prepares the local file asynchronously. No sound or microphone needed.
    let player = AVPlayer(url: url)
    defer { player.replaceCurrentItem(with: nil) }
    guard let item = player.currentItem else { throw CheckFailure(module: "AVFoundation") }
    for _ in 0..<200 {
        if item.status != .unknown { break }
        try await Task.sleep(nanoseconds: 50_000_000)
    }
    try check("AVFoundation", item.status == .readyToPlay && abs(item.duration.seconds - 0.5) < 0.01)
    let range = CMTimeRange(start: .zero, duration: item.duration)
    try check("CoreMedia", range.containsTime(CMTime(value: 1, timescale: 4)) && !range.containsTime(range.end))

    let controller = AVPlayerViewController()
    controller.player = player
    controller.loadViewIfNeeded()
    controller.selectSpeed(AVPlaybackSpeed(rate: 1.5, localizedName: "Fast"))
    try check("AVKit", controller.contentOverlayView?.superview === controller.view && player.defaultRate == 1.5)
}

@MainActor private func testSystemControllers() throws {
    // Load the views without presenting them, so no system picker or external browser opens.
    let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    try check("Photos", status != .restricted && PHPhotoLibrary.authorizationStatus(for: .addOnly) == .authorized)
    var options = PHPickerConfiguration(photoLibrary: .shared())
    options.filter = .images
    options.selectionLimit = 3
    let picker = PHPickerViewController(configuration: options)
    picker.loadViewIfNeeded()
    options.selectionLimit = 1
    try check("PhotosUI", picker.configuration.selectionLimit == 3 && picker.configuration.filter == .images
              && picker.modalPresentationStyle == .overFullScreen && !picker.view.bounds.isEmpty)

    let configuration = SFSafariViewController.Configuration()
    configuration.barCollapsingEnabled = false
    let browser = SFSafariViewController(url: URL(string: "https://example.invalid/")!, configuration: configuration)
    browser.loadViewIfNeeded()
    configuration.barCollapsingEnabled = true
    try check("SafariServices", !browser.configuration.barCollapsingEnabled
              && browser.modalPresentationStyle == .overFullScreen && !browser.view.bounds.isEmpty)
}
