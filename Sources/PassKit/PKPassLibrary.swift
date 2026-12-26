import UIKit
import UIKitPlatform

/// What happened when passes were handed to the wallet.
public enum PKPassLibraryAddPassesStatus: Int, Sendable {
    case didAddPasses = 0
    /// The wallet app has the passes and shows them for the user to add.
    case shouldReviewPasses = 1
    case didCancelAddPasses = 2
}

/// How a request to suppress the wallet's automatic presentation went.
public enum PKAutomaticPassPresentationSuppressionResult: UInt, Sendable {
    case notSupported = 0
    case alreadyPresenting = 1
    case denied = 2
    case cancelled = 3
    case success = 4
}

/// Identifies a request to suppress the wallet's automatic presentation, to end it.
public typealias PKSuppressionRequestToken = Int

/// The names of the pass library's notifications.
public struct PKPassLibraryNotificationName: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }

    public static let PKPassLibraryDidChange = PKPassLibraryNotificationName("PKPassLibraryDidChangeNotification")
    public static let PKPassLibraryRemotePaymentPassesDidChange = PKPassLibraryNotificationName("PKPassLibraryRemotePaymentPassesDidChangeNotification")
}

/// The keys of the pass library's notifications' user info.
public struct PKPassLibraryNotificationKey: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    public static let addedPassesUserInfoKey = PKPassLibraryNotificationKey(rawValue: "PKPassLibraryAddedPassesUserInfoKey")
    public static let replacementPassesUserInfoKey = PKPassLibraryNotificationKey(rawValue: "PKPassLibraryReplacementPassesUserInfoKey")
    public static let removedPassInfosUserInfoKey = PKPassLibraryNotificationKey(rawValue: "PKPassLibraryRemovedPassInfosUserInfoKey")
    public static let passTypeIdentifierUserInfoKey = PKPassLibraryNotificationKey(rawValue: "PKPassLibraryPassTypeIdentifierUserInfoKey")
    public static let serialNumberUserInfoKey = PKPassLibraryNotificationKey(rawValue: "PKPassLibrarySerialNumberUserInfoKey")
    public static let recoveredPassesUserInfoKey = PKPassLibraryNotificationKey(rawValue: "PKPassLibraryRecoveredPassesUserInfoKey")
}

/// The user's wallet. Android has no wallet that other apps can read, so on Android this only hands passes to the
/// wallet app (whichever app opens `application/vnd.apple.pkpass` files: Google Wallet does), which shows them for
/// the user to add. Reading, replacing or removing passes, and the secure element's cards, are unavailable.
open class PKPassLibrary: NSObject {
    public enum AuthorizationStatus: Int, Sendable {
        case notDetermined = -1
        case denied = 0
        case authorized = 1
        case restricted = 2
    }

    public enum Capability: Int, Sendable {
        /// Adding passes without showing them to the user first.
        case backgroundAddPasses = 0
    }

    public override init() { super.init() }

    /// Whether passes can be handed to a wallet app: true where the platform can open files in other apps.
    open class func isPassLibraryAvailable() -> Bool {
        _PassPlatform.documents != nil
    }

    /// Android's wallets never let an app add passes unseen: always `.restricted`.
    open func authorizationStatus(for capability: PKPassLibrary.Capability) -> PKPassLibrary.AuthorizationStatus { .restricted }

    open func requestAuthorization(for capability: PKPassLibrary.Capability,
                                   completion: @escaping @Sendable (PKPassLibrary.AuthorizationStatus) -> Void) {
        completion(.restricted)
    }

    open func requestAuthorization(for capability: PKPassLibrary.Capability) async -> PKPassLibrary.AuthorizationStatus { .restricted }

    /// Hands the passes to the wallet app, which shows them for the user to add: `.shouldReviewPasses` when it
    /// opened, `.didCancelAddPasses` when no app could.
    open func addPasses(_ passes: [PKPass], withCompletionHandler completion: (@Sendable (PKPassLibraryAddPassesStatus) -> Void)? = nil) {
        let archives = passes.map(\._archive)
        _onMain { (_: Void) in
            let status = _PassPlatform.open(archives)
            completion?(status)
        }(())
    }

    open func addPasses(_ passes: [PKPass]) async -> PKPassLibraryAddPassesStatus {
        await withCheckedContinuation { continuation in
            addPasses(passes) { continuation.resume(returning: $0) }
        }
    }

    /// The `.pkpass` files' data; `.didCancelAddPasses` when one isn't a pass.
    open func addPasses(data passesData: [Data], completion completionHandler: @escaping @Sendable (PKPassLibraryAddPassesStatus) -> Void) {
        guard let passes = try? passesData.map(PKPass.init(data:)) else { return completionHandler(.didCancelAddPasses) }
        addPasses(passes, withCompletionHandler: completionHandler)
    }

    open func addPasses(data passesData: [Data]) async -> PKPassLibraryAddPassesStatus {
        await withCheckedContinuation { continuation in
            addPasses(data: passesData) { continuation.resume(returning: $0) }
        }
    }

    /// A `.pkpasses` file: a zip archive of `.pkpass` files.
    open func addPasses(fromArchiveData passesArchiveData: Data, completion completionHandler: @escaping @Sendable (PKPassLibraryAddPassesStatus) -> Void) {
        guard let passes = PKPass._passes(inArchive: passesArchiveData) else { return completionHandler(.didCancelAddPasses) }
        addPasses(passes, withCompletionHandler: completionHandler)
    }

    open func addPasses(fromArchiveData passesArchiveData: Data) async -> PKPassLibraryAddPassesStatus {
        await withCheckedContinuation { continuation in
            addPasses(fromArchiveData: passesArchiveData) { continuation.resume(returning: $0) }
        }
    }

    open func addPasses(fromArchiveAt passesArchiveFileURL: URL, completion completionHandler: @escaping @Sendable (PKPassLibraryAddPassesStatus) -> Void) {
        guard let data = try? Data(contentsOf: passesArchiveFileURL) else { return completionHandler(.didCancelAddPasses) }
        addPasses(fromArchiveData: data, completion: completionHandler)
    }

    open func addPasses(fromArchiveAt passesArchiveFileURL: URL) async -> PKPassLibraryAddPassesStatus {
        await withCheckedContinuation { continuation in
            addPasses(fromArchiveAt: passesArchiveFileURL) { continuation.resume(returning: $0) }
        }
    }

    /// Android's wallets present themselves for NFC readers as the system decides: always `.notSupported`.
    open class func requestAutomaticPassPresentationSuppression(
        responseHandler: @escaping (PKAutomaticPassPresentationSuppressionResult) -> Void) -> PKSuppressionRequestToken {
        responseHandler(.notSupported)
        return 0
    }

    open class func endAutomaticPassPresentationSuppression(withRequestToken requestToken: PKSuppressionRequestToken) {}

    /// False: nothing suppresses the wallet.
    open class func isSuppressingAutomaticPassPresentation() -> Bool { false }

    // MARK: Unavailable on Android

    @available(Android, unavailable, message: "Not available on Android: Android's wallets don't let other apps read their passes")
    open func passes() -> [PKPass] { fatalError("Not available on Android: Android's wallets don't let other apps read their passes") }

    @available(Android, unavailable, message: "Not available on Android: Android's wallets don't let other apps read their passes")
    open func passes(of passType: PKPassType) -> [PKPass] {
        fatalError("Not available on Android: Android's wallets don't let other apps read their passes")
    }

    @available(Android, unavailable, message: "Not available on Android: Android's wallets don't let other apps read their passes")
    open func containsPass(_ pass: PKPass) -> Bool {
        fatalError("Not available on Android: Android's wallets don't let other apps read their passes")
    }

    @available(Android, unavailable, message: "Not available on Android: Android's wallets don't let other apps read their passes")
    open func pass(withPassTypeIdentifier identifier: String, serialNumber: String) -> PKPass? {
        fatalError("Not available on Android: Android's wallets don't let other apps read their passes")
    }

    @available(Android, unavailable, message: "Not available on Android: Android's wallets don't let other apps remove their passes")
    open func removePass(_ pass: PKPass) {
        fatalError("Not available on Android: Android's wallets don't let other apps remove their passes")
    }

    @available(Android, unavailable, message: "Not available on Android: Android's wallets don't let other apps replace their passes")
    open func replacePass(with pass: PKPass) -> Bool {
        fatalError("Not available on Android: Android's wallets don't let other apps replace their passes")
    }

    @available(Android, unavailable, message: "Not available on Android: Android's wallets don't share their secure element cards")
    open func passes(withReaderIdentifier readerIdentifier: String) -> Set<PKSecureElementPass> {
        fatalError("Not available on Android: Android's wallets don't share their secure element cards")
    }

    @available(Android, unavailable, message: "Not available on Android: Android's wallets don't share their secure element cards")
    open var remoteSecureElementPasses: [PKSecureElementPass] {
        fatalError("Not available on Android: Android's wallets don't share their secure element cards")
    }

    @available(*, deprecated, renamed: "remoteSecureElementPasses")
    @available(Android, unavailable, message: "Not available on Android: Android's wallets don't share their secure element cards")
    open func remotePaymentPasses() -> [PKPaymentPass] {
        fatalError("Not available on Android: Android's wallets don't share their secure element cards")
    }

    @available(Android, unavailable, message: "Not available on Android: Android's wallets don't share their secure element cards")
    open func present(_ pass: PKSecureElementPass) {
        fatalError("Not available on Android: Android's wallets don't share their secure element cards")
    }

    @available(Android, unavailable, message: "Not available on Android: provisioning into the wallet's secure element goes through the wallet issuer's own SDK")
    open func canAddSecureElementPass(primaryAccountIdentifier: String) -> Bool {
        fatalError("Not available on Android: provisioning into the wallet's secure element goes through the wallet issuer's own SDK")
    }

    @available(*, deprecated, renamed: "canAddSecureElementPass(primaryAccountIdentifier:)")
    @available(Android, unavailable, message: "Not available on Android: provisioning into the wallet's secure element goes through the wallet issuer's own SDK")
    open func canAddPaymentPass(withPrimaryAccountIdentifier primaryAccountIdentifier: String) -> Bool {
        fatalError("Not available on Android: provisioning into the wallet's secure element goes through the wallet issuer's own SDK")
    }

    @available(Android, unavailable, message: "Not available on Android: FeliCa passes are Apple Wallet's")
    open func canAddFelicaPass() -> Bool { fatalError("Not available on Android: FeliCa passes are Apple Wallet's") }

    @available(Android, unavailable, message: "Not available on Android: Android's wallets don't share their secure element cards")
    open var isSecureElementPassActivationAvailable: Bool {
        fatalError("Not available on Android: Android's wallets don't share their secure element cards")
    }

    @available(*, deprecated, renamed: "isSecureElementPassActivationAvailable")
    @available(Android, unavailable, message: "Not available on Android: Android's wallets don't share their secure element cards")
    open class func isPaymentPassActivationAvailable() -> Bool {
        fatalError("Not available on Android: Android's wallets don't share their secure element cards")
    }

    @available(*, deprecated, renamed: "isSecureElementPassActivationAvailable")
    @available(Android, unavailable, message: "Not available on Android: Android's wallets don't share their secure element cards")
    open func isPaymentPassActivationAvailable() -> Bool {
        fatalError("Not available on Android: Android's wallets don't share their secure element cards")
    }

    @available(Android, unavailable, message: "Not available on Android: Android's wallets don't share their secure element cards")
    open func activate(_ secureElementPass: PKSecureElementPass, activationData: Data, completion: (@Sendable (Bool, (any Error)?) -> Void)? = nil) {
        fatalError("Not available on Android: Android's wallets don't share their secure element cards")
    }

    @available(Android, unavailable, message: "Not available on Android: Android's wallets don't share their secure element cards")
    open func activate(_ secureElementPass: PKSecureElementPass, activationData: Data) async throws -> Bool {
        fatalError("Not available on Android: Android's wallets don't share their secure element cards")
    }

    @available(*, deprecated, renamed: "activate(_:activationData:completion:)")
    @available(Android, unavailable, message: "Not available on Android: Android's wallets don't share their secure element cards")
    open func activate(_ paymentPass: PKPaymentPass, withActivationData activationData: Data, completion: ((Bool, any Error) -> Void)? = nil) {
        fatalError("Not available on Android: Android's wallets don't share their secure element cards")
    }

    @available(*, deprecated, renamed: "activate(_:activationData:completion:)")
    @available(Android, unavailable, message: "Not available on Android: Android's wallets don't share their secure element cards")
    open func activate(_ paymentPass: PKPaymentPass, withActivationCode activationCode: String, completion: ((Bool, any Error) -> Void)? = nil) {
        fatalError("Not available on Android: Android's wallets don't share their secure element cards")
    }

    @available(Android, unavailable, message: "Not available on Android: Android's wallets don't share their secure element cards")
    open func serviceProviderData(for secureElementPass: PKSecureElementPass, completion: @escaping @Sendable (Data?, (any Error)?) -> Void) {
        fatalError("Not available on Android: Android's wallets don't share their secure element cards")
    }

    @available(Android, unavailable, message: "Not available on Android: Android's wallets don't share their secure element cards")
    open func serviceProviderData(for secureElementPass: PKSecureElementPass) async throws -> Data {
        fatalError("Not available on Android: Android's wallets don't share their secure element cards")
    }

    @available(Android, unavailable, message: "Not available on Android: Android's wallets don't share their secure element cards")
    open func encryptedServiceProviderData(for secureElementPass: PKSecureElementPass,
                                           completion: @escaping @Sendable ([AnyHashable: Any]?, (any Error)?) -> Void) {
        fatalError("Not available on Android: Android's wallets don't share their secure element cards")
    }

    @available(Android, unavailable, message: "Not available on Android: Android's wallets don't share their secure element cards")
    open func encryptedServiceProviderData(for secureElementPass: PKSecureElementPass) async throws -> [AnyHashable: Any] {
        fatalError("Not available on Android: Android's wallets don't share their secure element cards")
    }

    @available(*, deprecated)
    @available(Android, unavailable, message: "Not available on Android: Android's wallets don't share their secure element cards")
    open func sign(_ signData: Data, using secureElementPass: PKSecureElementPass, completion: @escaping @Sendable (Data?, Data?, (any Error)?) -> Void) {
        fatalError("Not available on Android: Android's wallets don't share their secure element cards")
    }

    @available(*, deprecated)
    @available(Android, unavailable, message: "Not available on Android: Android's wallets don't share their secure element cards")
    open func sign(_ signData: Data, using secureElementPass: PKSecureElementPass) async throws -> (Data, Data) {
        fatalError("Not available on Android: Android's wallets don't share their secure element cards")
    }
}

extension PKPass {
    /// The passes of a `.pkpasses` archive; nil when it isn't one or a pass in it isn't valid.
    static func _passes(inArchive data: Data) -> [PKPass]? {
        guard let files = try? _ZipArchive.entries(of: data) else { return nil }
        let names = files.keys.filter { $0.lowercased().hasSuffix(".pkpass") }.sorted()
        guard !names.isEmpty else { return nil }
        return try? names.map { try PKPass(data: files[$0]!) }
    }
}

/// Where passes go: the platform's document services, which open files in other apps.
enum _PassPlatform {
    static let mimeType = "application/vnd.apple.pkpass"

    static var documents: (any DocumentServices)? {
        DocumentServicesOverride.documents ?? (Platforms.current as? any DocumentServicesProviding)?.documentServices
    }

    /// Writes each pass to the temporary directory and opens it in the wallet app, the first last so that it's on
    /// top.
    @MainActor static func open(_ archives: [Data]) -> PKPassLibraryAddPassesStatus {
        guard !archives.isEmpty, let documents else { return .didCancelAddPasses }
        let folder = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("PassKit-\(UUID().uuidString)", isDirectory: true)
        guard (try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)) != nil else { return .didCancelAddPasses }
        var opened = false
        for (index, archive) in archives.enumerated().reversed() {
            let file = folder.appendingPathComponent("pass-\(index + 1).pkpass")
            guard (try? archive.write(to: file)) != nil else { continue }
            if documents.viewFile(path: file.path, mimeType: mimeType, chooserTitle: nil) { opened = true }
        }
        return opened ? .shouldReviewPasses : .didCancelAddPasses
    }
}

extension PKPassLibrary {
    /// Android's page for contactless payments (`android.settings.NFC_PAYMENT_SETTINGS`), where the user picks the
    /// wallet app that pays and goes on to add a card in it. Does nothing when the device has no such page.
    public func openPaymentSetup() {
        _onMain { (_: Void) in
            guard let settings = SystemPlatforms.current?.system as? any SystemSettingsService,
                  settings.canOpenSystemSettings(action: _PassPlatform.paymentSettings) else { return }
            _ = settings.openSystemSettings(action: _PassPlatform.paymentSettings)
        }(())
    }

    /// The same page as `openPaymentSetup()`: Android's wallets don't take a merchant to set up a card for.
    public func openPaymentSetup(merchantIdentifier: String) { openPaymentSetup() }
}

extension _PassPlatform {
    static let paymentSettings = "android.settings.NFC_PAYMENT_SETTINGS"
}
