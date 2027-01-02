import Foundation
import UIKit
import UIKitPlatform

// Identity verification: the request types are values as on iOS, and `PKIdentityAuthorizationController` asks
// `IdentityDocumentProviders.current` for documents. The default asks Android's Credential Manager for a wallet
// app's document; without Credential Manager in the app, nothing can be requested, as on an iPhone without an ID in
// Wallet, and requests fail with `PKIdentityError.notSupported`.

/// The domain of `PKIdentityError`s as `NSError`s.
public let PKIdentityErrorDomain: String = "PKIdentityErrorDomain"

/// Why an identity request failed.
public struct PKIdentityError: CustomNSError, Hashable, @unchecked Sendable {
    public enum Code: Int, Sendable, Equatable {
        case unknown = 0
        case notSupported = 1
        case cancelled = 2
        case networkUnavailable = 3
        case noElementsRequested = 4
        case requestAlreadyInProgress = 5
        case invalidNonce = 6
        case invalidElement = 7
        case regionNotSupported = 8
    }

    public let _nsError: NSError

    public init(_ code: Code, userInfo: [String: Any] = [:]) {
        _nsError = NSError(domain: PKIdentityErrorDomain, code: code.rawValue, userInfo: userInfo)
    }

    public init(_nsError error: NSError) { _nsError = error }

    public static var errorDomain: String { PKIdentityErrorDomain }
    public var errorCode: Int { _nsError.code }
    public var errorUserInfo: [String: Any] { _nsError.userInfo }
    /// The code; one it doesn't know reads as `.unknown`.
    public var code: Code { Code(rawValue: _nsError.code) ?? .unknown }
    public var userInfo: [String: Any] { _nsError.userInfo }

    public static var unknown: Code { .unknown }
    public static var notSupported: Code { .notSupported }
    public static var cancelled: Code { .cancelled }
    public static var networkUnavailable: Code { .networkUnavailable }
    public static var noElementsRequested: Code { .noElementsRequested }
    public static var requestAlreadyInProgress: Code { .requestAlreadyInProgress }
    public static var invalidNonce: Code { .invalidNonce }
    public static var invalidElement: Code { .invalidElement }
    public static var regionNotSupported: Code { .regionNotSupported }

    public static func == (lhs: PKIdentityError, rhs: PKIdentityError) -> Bool { lhs._nsError.isEqual(rhs._nsError) }
    public func hash(into hasher: inout Hasher) {
        hasher.combine(_nsError.domain)
        hasher.combine(_nsError.code)
    }
}

extension PKIdentityError.Code {
    /// Lets `catch PKIdentityError.cancelled` match.
    public static func ~= (match: PKIdentityError.Code, error: any Error) -> Bool {
        let error = error as NSError
        return error.domain == PKIdentityErrorDomain && error.code == match.rawValue
    }
}

// MARK: Elements

/// A piece of a document a request asks for: a name, the birth date, an age threshold.
open class PKIdentityElement: NSObject, NSCopying, @unchecked Sendable {
    /// The element's ISO 18013-5 name ("given_name", "age_over_21").
    let _identifier: String

    init(_ identifier: String) {
        _identifier = identifier
        super.init()
    }

    open class var givenName: PKIdentityElement { PKIdentityElement("given_name") }
    open class var familyName: PKIdentityElement { PKIdentityElement("family_name") }
    open class var name: PKIdentityElement { PKIdentityElement("name") }
    open class var portrait: PKIdentityElement { PKIdentityElement("portrait") }
    open class var address: PKIdentityElement { PKIdentityElement("resident_address") }
    open class var dateOfBirth: PKIdentityElement { PKIdentityElement("birth_date") }
    open class var age: PKIdentityElement { PKIdentityElement("age_in_years") }
    open class var sex: PKIdentityElement { PKIdentityElement("sex") }
    open class var nationality: PKIdentityElement { PKIdentityElement("nationality") }
    open class var placeOfBirth: PKIdentityElement { PKIdentityElement("birth_place") }
    open class var height: PKIdentityElement { PKIdentityElement("height") }
    open class var weight: PKIdentityElement { PKIdentityElement("weight") }
    open class var eyeColor: PKIdentityElement { PKIdentityElement("eye_colour") }
    open class var hairColor: PKIdentityElement { PKIdentityElement("hair_colour") }
    open class var organDonorStatus: PKIdentityElement { PKIdentityElement("organ_donor") }
    open class var veteranStatus: PKIdentityElement { PKIdentityElement("veteran") }
    open class var signatureUsualMark: PKIdentityElement { PKIdentityElement("signature_usual_mark") }
    open class var documentNumber: PKIdentityElement { PKIdentityElement("document_number") }
    open class var documentIssueDate: PKIdentityElement { PKIdentityElement("issue_date") }
    open class var documentExpirationDate: PKIdentityElement { PKIdentityElement("expiry_date") }
    open class var issuingAuthority: PKIdentityElement { PKIdentityElement("issuing_authority") }
    open class var drivingPrivileges: PKIdentityElement { PKIdentityElement("driving_privileges") }
    open class var documentDHSComplianceStatus: PKIdentityElement { PKIdentityElement("DHS_compliance") }
    open class var dhsTemporaryLawfulStatus: PKIdentityElement { PKIdentityElement("DHS_temporary_lawful_status") }

    /// Whether the holder is at least `age` years old, without the birth date.
    @discardableResult
    open class func age(atLeast age: Int) -> Self {
        PKIdentityElement(String(format: "age_over_%02d", age)) as! Self
    }

    open func copy(with zone: NSZone? = nil) -> Any { self }

    open override func isEqual(_ object: Any?) -> Bool { (object as? PKIdentityElement)?._identifier == _identifier }
    open override var hash: Int { _identifier.hashValue }
    open override var description: String { "<PKIdentityElement: \(_identifier)>" }
}

/// Whether the requester may keep an element, and for how long.
open class PKIdentityIntentToStore: NSObject, NSCopying, @unchecked Sendable {
    /// How many days the element may be kept: nil for no limit, 0 for not at all.
    let _days: Int?

    init(days: Int?) {
        _days = days
        super.init()
    }

    open class var willNotStore: PKIdentityIntentToStore { PKIdentityIntentToStore(days: 0) }
    open class var mayStore: PKIdentityIntentToStore { PKIdentityIntentToStore(days: nil) }

    @discardableResult
    open class func mayStore(days: Int) -> Self { PKIdentityIntentToStore(days: days) as! Self }

    open func copy(with zone: NSZone? = nil) -> Any { self }

    open override func isEqual(_ object: Any?) -> Bool { (object as? PKIdentityIntentToStore)?._days == _days }
    open override var hash: Int { _days.hashValue }
}

// MARK: Descriptors

/// A kind of document and the elements wanted from it.
public protocol PKIdentityDocumentDescriptor: NSObjectProtocol {
    var elements: [PKIdentityElement] { get }
    var issuerIdentifiers: [Data] { get set }
    func intentToStore(element: PKIdentityElement) -> PKIdentityIntentToStore?
    func addElements(_ elements: [PKIdentityElement], intentToStore: PKIdentityIntentToStore)
}

/// The elements a descriptor asks for, in order, with their intents.
struct _PKIdentityElements {
    var entries: [(PKIdentityElement, PKIdentityIntentToStore)] = []

    var elements: [PKIdentityElement] { entries.map(\.0) }

    func intent(for element: PKIdentityElement) -> PKIdentityIntentToStore? {
        entries.first { $0.0.isEqual(element) }?.1
    }

    mutating func add(_ elements: [PKIdentityElement], _ intent: PKIdentityIntentToStore) {
        for element in elements {
            if let index = entries.firstIndex(where: { $0.0.isEqual(element) }) {
                entries[index].1 = intent
            } else {
                entries.append((element, intent))
            }
        }
    }
}

/// A driver's license (an ISO 18013-5 mobile driving license).
open class PKIdentityDriversLicenseDescriptor: NSObject, PKIdentityDocumentDescriptor, @unchecked Sendable {
    private var _elements = _PKIdentityElements()

    public override init() { super.init() }

    open var elements: [PKIdentityElement] { _elements.elements }
    open var issuerIdentifiers: [Data] = []
    open func intentToStore(element: PKIdentityElement) -> PKIdentityIntentToStore? { _elements.intent(for: element) }
    open func addElements(_ elements: [PKIdentityElement], intentToStore: PKIdentityIntentToStore) { _elements.add(elements, intentToStore) }
}

/// A photo ID that isn't a driver's license.
open class PKIdentityPhotoIDDescriptor: NSObject, PKIdentityDocumentDescriptor, @unchecked Sendable {
    private var _elements = _PKIdentityElements()

    public override init() { super.init() }

    open var elements: [PKIdentityElement] { _elements.elements }
    open var issuerIdentifiers: [Data] = []
    open func intentToStore(element: PKIdentityElement) -> PKIdentityIntentToStore? { _elements.intent(for: element) }
    open func addElements(_ elements: [PKIdentityElement], intentToStore: PKIdentityIntentToStore) { _elements.add(elements, intentToStore) }
}

/// A national ID card, optionally of one region.
open class PKIdentityNationalIDCardDescriptor: NSObject, PKIdentityDocumentDescriptor, @unchecked Sendable {
    private var _elements = _PKIdentityElements()

    public override init() { super.init() }

    public var region: Locale.Region?
    open var elements: [PKIdentityElement] { _elements.elements }
    open var issuerIdentifiers: [Data] = []
    open func intentToStore(element: PKIdentityElement) -> PKIdentityIntentToStore? { _elements.intent(for: element) }
    open func addElements(_ elements: [PKIdentityElement], intentToStore: PKIdentityIntentToStore) { _elements.add(elements, intentToStore) }
}

/// Any one of several kinds of document; the elements added go to each.
open class PKIdentityAnyOfDescriptor: NSObject, PKIdentityDocumentDescriptor, @unchecked Sendable {
    private let _descriptors: [any PKIdentityDocumentDescriptor]
    private var _elements = _PKIdentityElements()

    public init(descriptors: [any PKIdentityDocumentDescriptor]) {
        _descriptors = descriptors
        super.init()
    }

    open var descriptors: [any PKIdentityDocumentDescriptor] { _descriptors }
    open var elements: [PKIdentityElement] { _elements.elements }
    open var issuerIdentifiers: [Data] = []
    open func intentToStore(element: PKIdentityElement) -> PKIdentityIntentToStore? { _elements.intent(for: element) }

    open func addElements(_ elements: [PKIdentityElement], intentToStore: PKIdentityIntentToStore) {
        _elements.add(elements, intentToStore)
        for descriptor in _descriptors { descriptor.addElements(elements, intentToStore: intentToStore) }
    }
}

// MARK: Requests and documents

/// What to ask for, for whom, and the nonce the response is bound to.
open class PKIdentityRequest: NSObject, @unchecked Sendable {
    public override init() { super.init() }

    open var descriptor: (any PKIdentityDocumentDescriptor)?
    open var nonce: Data?
    open var merchantIdentifier: String?
    /// The Info.plist key whose string says why the app asks.
    open var usageDescriptionKey: String?
}

/// The response: the document's elements, encrypted for the requester's server.
open class PKIdentityDocument: NSObject, @unchecked Sendable {
    private let _data: Data

    /// A document a provider received, for `IdentityDocumentProvider`s to hand back.
    public init(encryptedData: Data) {
        _data = encryptedData
        super.init()
    }

    open var encryptedData: Data { _data }
}

/// Wallet's details of an identity document; nothing on Android makes one.
open class PKIdentityDocumentMetadata: NSObject, @unchecked Sendable {
    init(credentialIdentifier: String, sharingInstanceIdentifier: String, cardTemplateIdentifier: String,
                cardConfigurationIdentifier: String, issuingCountryCode: String, serverEnvironmentIdentifier: String = "") {
        self.credentialIdentifier = credentialIdentifier
        self.sharingInstanceIdentifier = sharingInstanceIdentifier
        self.cardTemplateIdentifier = cardTemplateIdentifier
        self.cardConfigurationIdentifier = cardConfigurationIdentifier
        self.issuingCountryCode = issuingCountryCode
        self.serverEnvironmentIdentifier = serverEnvironmentIdentifier
        super.init()
    }

    open private(set) var credentialIdentifier: String
    open private(set) var sharingInstanceIdentifier: String
    open private(set) var cardTemplateIdentifier: String
    open private(set) var cardConfigurationIdentifier: String
    open private(set) var issuingCountryCode: String
    open var serverEnvironmentIdentifier: String
}

// MARK: Providers

/// Where identity documents come from. The default, `CredentialManagerIdentityProvider`, asks Credential Manager's
/// digital credentials; set `IdentityDocumentProviders.current` to get documents another way.
public protocol IdentityDocumentProvider: AnyObject, Sendable {
    /// Whether a document of the descriptor's kind can be asked for.
    func canRequestDocument(_ descriptor: any PKIdentityDocumentDescriptor) async -> Bool
    /// Asks the user for the document; throws `PKIdentityError`s.
    func requestDocument(_ request: PKIdentityRequest) async throws -> PKIdentityDocument
    /// Stops the request that's running, which then throws `PKIdentityError.cancelled`.
    func cancelRequest()
}

public enum IdentityDocumentProviders {
    private static let lock = NSLock()
    private nonisolated(unsafe) static var _current: any IdentityDocumentProvider = CredentialManagerIdentityProvider()

    /// `CredentialManagerIdentityProvider` by default.
    public static var current: any IdentityDocumentProvider {
        get { lock.lock(); defer { lock.unlock() }; return _current }
        set { lock.lock(); _current = newValue; lock.unlock() }
    }
}

/// No documents: none can be requested, and requests throw `PKIdentityError.notSupported`.
public final class UnavailableIdentityDocumentProvider: IdentityDocumentProvider {
    public init() {}
    public func canRequestDocument(_ descriptor: any PKIdentityDocumentDescriptor) async -> Bool { false }
    public func requestDocument(_ request: PKIdentityRequest) async throws -> PKIdentityDocument { throw PKIdentityError(.notSupported) }
    public func cancelRequest() {}
}

/// Asks for identity documents, one request at a time.
open class PKIdentityAuthorizationController: NSObject, @unchecked Sendable {
    private let _lock = NSLock()
    private var _running = false

    public override init() { super.init() }

    open func checkCanRequestDocument(_ descriptor: any PKIdentityDocumentDescriptor, completion: @escaping @Sendable (Bool) -> Void) {
        nonisolated(unsafe) let descriptor = descriptor
        Task { completion(await self.canRequestDocument(descriptor)) }
    }

    @discardableResult
    open func canRequestDocument(_ descriptor: any PKIdentityDocumentDescriptor) async -> Bool {
        await IdentityDocumentProviders.current.canRequestDocument(descriptor)
    }

    open func requestDocument(_ request: PKIdentityRequest, completion: @escaping @Sendable (PKIdentityDocument?, (any Error)?) -> Void) {
        nonisolated(unsafe) let request = request
        Task {
            do { completion(try await self.requestDocument(request), nil) } catch { completion(nil, error) }
        }
    }

    /// The document the user agreed to share. Throws `noElementsRequested` for a request without elements and
    /// `requestAlreadyInProgress` while another request runs.
    @discardableResult
    open func requestDocument(_ request: PKIdentityRequest) async throws -> PKIdentityDocument {
        guard let descriptor = request.descriptor, !descriptor.elements.isEmpty else { throw PKIdentityError(.noElementsRequested) }
        let started: Bool = _lock.withLock {
            if _running { return false }
            _running = true
            return true
        }
        guard started else { throw PKIdentityError(.requestAlreadyInProgress) }
        defer { _lock.withLock { _running = false } }
        return try await IdentityDocumentProviders.current.requestDocument(request)
    }

    open func cancelRequest() {
        if _lock.withLock({ _running }) { IdentityDocumentProviders.current.cancelRequest() }
    }
}

// MARK: The button

/// The button that starts identity verification: a rounded black button with its label's words, outlined or not.
@preconcurrency @MainActor open class PKIdentityButton: UIControl {
    public enum Label: Int, Sendable, Equatable {
        case verifyIdentity = 0
        case verify = 1
        case verifyAge = 2
        case `continue` = 3
    }

    public enum Style: Int, Sendable, Equatable {
        case black = 0
        case blackOutline = 1
    }

    private let _label: Label
    private let _style: Style
    private let _title = UILabel()

    /// The corners' radius; 4 by default.
    open var cornerRadius: CGFloat = 4 {
        didSet { layer.cornerRadius = cornerRadius }
    }

    public init(label: PKIdentityButton.Label, style: PKIdentityButton.Style) {
        _label = label
        _style = style
        super.init(frame: .zero)
        _setUp()
    }

    public required init?(coder: NSCoder) {
        _label = .verifyIdentity
        _style = .black
        super.init(coder: coder)
        _setUp()
    }

    private var _text: String {
        switch _label {
        case .verifyIdentity: "Verify Identity"
        case .verify: "Verify"
        case .verifyAge: "Verify Age"
        case .continue: "Continue"
        }
    }

    private func _setUp() {
        backgroundColor = .black
        layer.cornerRadius = cornerRadius
        layer.borderWidth = _style == .blackOutline ? 1 : 0
        layer.borderColor = UIColor.white.withAlphaComponent(0.6).cgColor
        clipsToBounds = true
        _title.text = _text
        _title.textColor = .white
        _title.font = UIFont.systemFont(ofSize: 17, weight: .semibold)
        _title.textAlignment = .center
        addSubview(_title)
        isAccessibilityElement = true
        accessibilityLabel = _text
        accessibilityTraits = .button
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        _title.frame = bounds
    }

    open override var isHighlighted: Bool {
        didSet { _title.alpha = isHighlighted ? 0.5 : 1 }
    }

    /// At least 140 by 44 points.
    open override var intrinsicContentSize: CGSize {
        let size = _title.intrinsicContentSize
        return CGSize(width: max(size.width + 32, 140), height: max(size.height, 44))
    }
}
