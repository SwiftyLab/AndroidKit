import Foundation

/// The StoreKit 1 error domain.
public let SKErrorDomain: String = "SKErrorDomain"

/// A StoreKit 1 error.
public struct SKError: CustomNSError, Hashable, @unchecked Sendable {
    public enum Code: Int, Hashable, Sendable {
        case unknown = 0
        case clientInvalid = 1
        case paymentCancelled = 2
        case paymentInvalid = 3
        case paymentNotAllowed = 4
        case storeProductNotAvailable = 5
        case cloudServicePermissionDenied = 6
        case cloudServiceNetworkConnectionFailed = 7
        case cloudServiceRevoked = 8
        case privacyAcknowledgementRequired = 9
        case unauthorizedRequestData = 10
        case invalidOfferIdentifier = 11
        case invalidSignature = 12
        case missingOfferParams = 13
        case invalidOfferPrice = 14
        case overlayCancelled = 15
        case overlayInvalidConfiguration = 16
        case overlayTimeout = 17
        case ineligibleForOffer = 18
        case unsupportedPlatform = 19
        case overlayPresentedInBackgroundScene = 20
        case paymentMethodBindingConfigurationRequired = 21

        /// Whether `error` is an `SKError` with this code.
        public static func ~= (match: Self, error: any Error) -> Bool {
            (error as? SKError)?.code == match
        }
    }

    public let code: SKError.Code
    public let userInfo: [String: Any]

    public init(_ code: SKError.Code, userInfo: [String: Any] = [:]) {
        self.code = code
        self.userInfo = userInfo
    }

    public static var errorDomain: String { SKErrorDomain }
    public var errorCode: Int { code.rawValue }
    public var errorUserInfo: [String: Any] { userInfo }

    public var localizedDescription: String {
        if let text = userInfo[NSLocalizedDescriptionKey] as? String { return text }
        switch code {
        case .paymentCancelled: return "The payment was cancelled."
        case .paymentInvalid: return "The payment isn't valid."
        case .paymentNotAllowed: return "Payments aren't allowed."
        case .storeProductNotAvailable: return "The product isn't available."
        case .clientInvalid: return "The client can't make this request."
        case .unsupportedPlatform: return "This isn't supported on this platform."
        default: return "A store error occurred (\(code.rawValue))."
        }
    }

    public static func == (lhs: SKError, rhs: SKError) -> Bool { lhs.code == rhs.code }
    public func hash(into hasher: inout Hasher) { hasher.combine(code) }

    public static var unknown: SKError.Code { .unknown }
    public static var clientInvalid: SKError.Code { .clientInvalid }
    public static var paymentCancelled: SKError.Code { .paymentCancelled }
    public static var paymentInvalid: SKError.Code { .paymentInvalid }
    public static var paymentNotAllowed: SKError.Code { .paymentNotAllowed }
    public static var storeProductNotAvailable: SKError.Code { .storeProductNotAvailable }
    public static var cloudServicePermissionDenied: SKError.Code { .cloudServicePermissionDenied }
    public static var cloudServiceNetworkConnectionFailed: SKError.Code { .cloudServiceNetworkConnectionFailed }
    public static var cloudServiceRevoked: SKError.Code { .cloudServiceRevoked }
    public static var privacyAcknowledgementRequired: SKError.Code { .privacyAcknowledgementRequired }
    public static var unauthorizedRequestData: SKError.Code { .unauthorizedRequestData }
    public static var invalidOfferIdentifier: SKError.Code { .invalidOfferIdentifier }
    public static var invalidSignature: SKError.Code { .invalidSignature }
    public static var missingOfferParams: SKError.Code { .missingOfferParams }
    public static var invalidOfferPrice: SKError.Code { .invalidOfferPrice }
    public static var overlayCancelled: SKError.Code { .overlayCancelled }
    public static var overlayInvalidConfiguration: SKError.Code { .overlayInvalidConfiguration }
    public static var overlayTimeout: SKError.Code { .overlayTimeout }
    public static var ineligibleForOffer: SKError.Code { .ineligibleForOffer }
    public static var unsupportedPlatform: SKError.Code { .unsupportedPlatform }
    public static var overlayPresentedInBackgroundScene: SKError.Code { .overlayPresentedInBackgroundScene }
    public static var paymentMethodBindingConfigurationRequired: SKError.Code { .paymentMethodBindingConfigurationRequired }

    /// The StoreKit 1 error for a StoreKit 2 one.
    init(_ error: any Error) {
        switch error {
        case let error as SKError: self = error
        case let error as Product.PurchaseError:
            switch error {
            case .invalidQuantity: self.init(.paymentInvalid)
            case .productUnavailable: self.init(.storeProductNotAvailable)
            case .purchaseNotAllowed: self.init(.paymentNotAllowed)
            case .ineligibleForOffer: self.init(.ineligibleForOffer)
            case .invalidOfferIdentifier: self.init(.invalidOfferIdentifier)
            case .invalidOfferPrice: self.init(.invalidOfferPrice)
            case .invalidOfferSignature: self.init(.invalidSignature)
            case .missingOfferParameters: self.init(.missingOfferParams)
            case .paymentMethodBindingConfigurationRequired: self.init(.paymentMethodBindingConfigurationRequired)
            default: self.init(.paymentNotAllowed)
            }
        case StoreKitError.userCancelled: self.init(.paymentCancelled)
        case StoreKitError.unsupported: self.init(.unsupportedPlatform)
        default: self.init(.unknown, userInfo: [NSUnderlyingErrorKey: error])
        }
    }
}

/// A StoreKit 1 product, made from a StoreKit 2 `Product`.
open class SKProduct: NSObject, @unchecked Sendable {
    /// The units of a subscription period.
    public enum PeriodUnit: UInt, Hashable, Sendable {
        case day = 0
        case week = 1
        case month = 2
        case year = 3
    }

    let product: Product?

    public override init() {
        product = nil
        super.init()
    }

    init(_ product: Product) {
        self.product = product
        super.init()
    }

    open var localizedDescription: String { product?.description ?? "" }
    open var localizedTitle: String { product?.displayName ?? "" }
    open var price: NSDecimalNumber { NSDecimalNumber(decimal: product?.price ?? 0) }
    open var priceLocale: Locale { product?.priceLocale ?? .current }
    open var productIdentifier: String { product?.id ?? "" }
    /// Always false: there's no store-hosted content on Android.
    open var isDownloadable: Bool { false }
    open var isFamilyShareable: Bool { product?.isFamilyShareable ?? false }
    open var downloadContentLengths: [NSNumber] { [] }
    open var contentVersion: String { "" }
    open var downloadContentVersion: String { "" }

    open var subscriptionPeriod: SKProductSubscriptionPeriod? {
        product?.subscription.map { SKProductSubscriptionPeriod($0.subscriptionPeriod) }
    }

    open var introductoryPrice: SKProductDiscount? {
        guard let product, let offer = product.subscription?.introductoryOffer else { return nil }
        return SKProductDiscount(offer, locale: product.priceLocale)
    }

    open var subscriptionGroupIdentifier: String? { product?.subscription?.subscriptionGroupID }

    open var discounts: [SKProductDiscount] {
        guard let product, let subscription = product.subscription else { return [] }
        return subscription.promotionalOffers.map { SKProductDiscount($0, locale: product.priceLocale) }
    }
}

/// A subscription's period, StoreKit 1's way.
open class SKProductSubscriptionPeriod: NSObject, @unchecked Sendable {
    private let period: Product.SubscriptionPeriod

    public override init() {
        period = .monthly
        super.init()
    }

    init(_ period: Product.SubscriptionPeriod) {
        self.period = period
        super.init()
    }

    open var numberOfUnits: Int { period.value }

    open var unit: SKProduct.PeriodUnit {
        switch period.unit {
        case .day: .day
        case .week: .week
        case .month: .month
        case .year: .year
        }
    }
}

/// A subscription offer, StoreKit 1's way.
open class SKProductDiscount: NSObject, @unchecked Sendable {
    /// How the user pays during the offer.
    public enum PaymentMode: UInt, Hashable, Sendable {
        case payAsYouGo = 0
        case payUpFront = 1
        case freeTrial = 2
    }

    /// Which kind of offer it is.
    public enum `Type`: UInt, Hashable, Sendable {
        case introductory = 0
        case subscription = 1
    }

    private let offer: Product.SubscriptionOffer?
    private let locale: Locale

    public override init() {
        offer = nil
        locale = .current
        super.init()
    }

    init(_ offer: Product.SubscriptionOffer, locale: Locale) {
        self.offer = offer
        self.locale = locale
        super.init()
    }

    open var price: NSDecimalNumber { NSDecimalNumber(decimal: offer?.price ?? 0) }
    open var priceLocale: Locale { locale }
    open var identifier: String? { offer?.id }
    open var subscriptionPeriod: SKProductSubscriptionPeriod { SKProductSubscriptionPeriod(offer?.period ?? .monthly) }
    open var numberOfPeriods: Int { offer?.periodCount ?? 0 }

    open var paymentMode: SKProductDiscount.PaymentMode {
        switch offer?.paymentMode {
        case .payUpFront?: .payUpFront
        case .freeTrial?: .freeTrial
        default: .payAsYouGo
        }
    }

    open var type: SKProductDiscount.`Type` { offer?.type == .introductory ? .introductory : .subscription }
}

/// The country of the store, StoreKit 1's way.
open class SKStorefront: NSObject, @unchecked Sendable {
    private let storefront: Storefront?

    public override init() {
        storefront = nil
        super.init()
    }

    init(_ storefront: Storefront) {
        self.storefront = storefront
        super.init()
    }

    /// ISO 3166-1 alpha-3, e.g. "USA".
    open var countryCode: String { storefront?.countryCode ?? "" }
    open var identifier: String { storefront?.id ?? "" }
}

extension NSNotification.Name {
    /// Posted when the storefront's country changes.
    public static let SKStorefrontCountryCodeDidChange = NSNotification.Name("SKStorefrontCountryCodeDidChangeNotification")
    /// Posted when the storefront changes.
    public static let SKStorefrontIdentifierDidChange = NSNotification.Name("SKStorefrontIdentifierDidChangeNotification")
}

// MARK: - Requests

/// What a request's delegate hears.
public protocol SKRequestDelegate: NSObjectProtocol {
    func requestDidFinish(_ request: SKRequest)
    func request(_ request: SKRequest, didFailWithError error: any Error)
}

extension SKRequestDelegate {
    public func requestDidFinish(_ request: SKRequest) {}
    public func request(_ request: SKRequest, didFailWithError error: any Error) {}
}

/// A request to the store; it keeps itself alive until it finishes.
open class SKRequest: NSObject {
    /// The delegate; `SKProductsRequest` calls it as an `SKProductsRequestDelegate` when it is one.
    open weak var delegate: (any SKRequestDelegate)?
    private var task: Task<Void, Never>?

    open func start() {
        task?.cancel()
        task = Task { @MainActor [self] in
            do {
                try await perform()
                guard !Task.isCancelled else { return }
                delegate?.requestDidFinish(self)
            } catch {
                guard !Task.isCancelled else { return }
                delegate?.request(self, didFailWithError: error)
            }
            task = nil
        }
    }

    open func cancel() {
        task?.cancel()
        task = nil
    }

    /// The request's work; subclasses override it.
    @MainActor func perform() async throws {}
}

/// What a products request's delegate hears.
public protocol SKProductsRequestDelegate: SKRequestDelegate {
    func productsRequest(_ request: SKProductsRequest, didReceive response: SKProductsResponse)
}

/// Asks the store provider for products.
open class SKProductsRequest: SKRequest, @unchecked Sendable {
    private let identifiers: Set<String>

    public init(productIdentifiers: Set<String>) {
        identifiers = productIdentifiers
        super.init()
    }

    @MainActor override func perform() async throws {
        let products = try await StoreProviders.current.products(for: identifiers.sorted())
        guard !Task.isCancelled else { return }
        let found = Set(products.map(\.id))
        let response = SKProductsResponse(products: products.map(SKProduct.init),
                                          invalidProductIdentifiers: identifiers.subtracting(found).sorted())
        (delegate as? any SKProductsRequestDelegate)?.productsRequest(self, didReceive: response)
    }
}

/// The products a request found, and the identifiers it didn't.
open class SKProductsResponse: NSObject, @unchecked Sendable {
    private let storedProducts: [SKProduct]
    private let storedInvalid: [String]

    public override init() {
        storedProducts = []
        storedInvalid = []
        super.init()
    }

    init(products: [SKProduct], invalidProductIdentifiers: [String]) {
        storedProducts = products
        storedInvalid = invalidProductIdentifiers
        super.init()
    }

    open var products: [SKProduct] { storedProducts }
    open var invalidProductIdentifiers: [String] { storedInvalid }
}
