import Foundation
import UIKit

extension AppStore {
    /// Whether the user can pay, as the store provider says.
    public static var canMakePayments: Bool { StoreProviders.current.canMakePayments }

    /// An identifier of this device for the store, the same each time on one install.
    public static var deviceVerificationID: UUID? { StoreProviders.current.deviceVerificationID }

    /// Brings the transactions up to date with the store, for a Restore Purchases button.
    public static func sync() async throws { try await StoreProviders.current.sync() }

    /// Shows where the user manages subscriptions: Google Play's subscriptions page unless the provider has its own.
    @MainActor public static func showManageSubscriptions(in scene: UIWindowScene) async throws {
        try await StoreProviders.current.showManageSubscriptions(in: scene, subscriptionGroupID: nil)
    }

    /// Shows where the user manages the subscriptions of a group.
    @MainActor public static func showManageSubscriptions(in scene: UIWindowScene, subscriptionGroupID: String) async throws {
        try await StoreProviders.current.showManageSubscriptions(in: scene, subscriptionGroupID: subscriptionGroupID)
    }

    /// Lets the user redeem an offer code: the provider's sheet, else Google Play's redeem page.
    @available(*, deprecated, message: "Use presentOfferCodeRedeemSheet(from:options:) instead.")
    @MainActor public static func presentOfferCodeRedeemSheet(in scene: UIWindowScene) async throws {
        do {
            _ = try await StoreProviders.current.presentOfferCodeRedeemSheet(from: StoreUI.topViewController(in: scene), options: [])
        } catch StoreKitError.unsupported {
            try StoreDefaults.open(URL(string: "https://play.google.com/redeem"))
        }
    }

    /// Lets the user redeem an offer code through the store provider, returning the transaction it made.
    @MainActor public static func presentOfferCodeRedeemSheet(from viewController: UIViewController, options: Set<RedeemOption> = []) async throws -> VerificationResult<Transaction> {
        try await StoreProviders.current.presentOfferCodeRedeemSheet(from: viewController, options: options)
    }

    /// The app's age rating code, when the store provider knows it.
    public static var ageRatingCode: Int? {
        get async { await StoreProviders.current.ageRatingCode() }
    }
}

extension AppStore {
    /// Which store server signed a value.
    public struct Environment: RawRepresentable, Equatable, Hashable, Sendable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let production = AppStore.Environment(rawValue: "Production")
        public static let sandbox = AppStore.Environment(rawValue: "Sandbox")
        public static let xcode = AppStore.Environment(rawValue: "Xcode")
        public typealias RawValue = String
    }

    /// The platform an app was first bought on.
    public struct Platform: RawRepresentable, Equatable, Hashable, Sendable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let iOS = AppStore.Platform(rawValue: "iOS")
        public static let macOS = AppStore.Platform(rawValue: "macOS")
        public static let tvOS = AppStore.Platform(rawValue: "tvOS")
        public static let visionOS = AppStore.Platform(rawValue: "visionOS")
        public static var managed: AppStore.Platform { Self(rawValue: "MANAGED") }
        public typealias RawValue = String
    }
}

/// An option for redeeming an offer code.
public struct RedeemOption: Equatable, Hashable, Sendable {
    let name: String
}

/// An error a store request answered with.
public struct InvalidRequestError: Error {
    public let code: Int64
    public let message: String

    public init(code: Int64, message: String) {
        self.code = code
        self.message = message
    }
}

// MARK: - Storefront

/// The country of the store the user buys from.
public struct Storefront: Identifiable, Sendable {
    /// The country as ISO 3166-1 alpha-3, e.g. "USA".
    public let countryCode: String
    /// The store's identifier for the country; on Android it's the alpha-3 code unless the provider sets one.
    public let id: String
    let currencyStorage: Locale.Currency?

    public typealias ID = String

    /// A storefront, for store providers. `countryCode` may be alpha-2 or alpha-3; the currency defaults to the
    /// country's.
    public init(countryCode: String, id: String? = nil, currency: Locale.Currency? = nil) {
        let alpha3 = Storefront.alpha3(for: countryCode) ?? countryCode.uppercased()
        self.countryCode = alpha3
        self.id = id ?? alpha3
        let alpha2 = Storefront.alpha2(for: alpha3)
        currencyStorage = currency ?? alpha2.flatMap { Locale(identifier: "und_\($0)").currency }
    }

    /// The currency prices are in.
    public var currency: Locale.Currency? { currencyStorage }

    /// The user's storefront, from the store provider.
    public static var current: Storefront? {
        get async { await StoreProviders.current.storefront() }
    }

    /// The device's region as a storefront.
    static var device: Storefront? {
        guard let region = Locale.current.region?.identifier, region.count == 2 else { return nil }
        return Storefront(countryCode: region)
    }

    static func alpha3(for code: String) -> String? {
        let upper = code.uppercased()
        if upper.count == 3, alpha2(for: upper) != nil { return upper }
        return countries[upper]
    }

    static func alpha2(for alpha3: String) -> String? { countriesByAlpha3[alpha3.uppercased()] }

    private static let countries: [String: String] = {
        let table = """
            AD AND AE ARE AF AFG AG ATG AI AIA AL ALB AM ARM AO AGO AQ ATA AR ARG AS ASM AT AUT AU AUS AW ABW AX ALA \
            AZ AZE BA BIH BB BRB BD BGD BE BEL BF BFA BG BGR BH BHR BI BDI BJ BEN BL BLM BM BMU BN BRN BO BOL BQ BES \
            BR BRA BS BHS BT BTN BV BVT BW BWA BY BLR BZ BLZ CA CAN CC CCK CD COD CF CAF CG COG CH CHE CI CIV CK COK \
            CL CHL CM CMR CN CHN CO COL CR CRI CU CUB CV CPV CW CUW CX CXR CY CYP CZ CZE DE DEU DJ DJI DK DNK DM DMA \
            DO DOM DZ DZA EC ECU EE EST EG EGY EH ESH ER ERI ES ESP ET ETH FI FIN FJ FJI FK FLK FM FSM FO FRO FR FRA \
            GA GAB GB GBR GD GRD GE GEO GF GUF GG GGY GH GHA GI GIB GL GRL GM GMB GN GIN GP GLP GQ GNQ GR GRC GS SGS \
            GT GTM GU GUM GW GNB GY GUY HK HKG HM HMD HN HND HR HRV HT HTI HU HUN ID IDN IE IRL IL ISR IM IMN IN IND \
            IO IOT IQ IRQ IR IRN IS ISL IT ITA JE JEY JM JAM JO JOR JP JPN KE KEN KG KGZ KH KHM KI KIR KM COM KN KNA \
            KP PRK KR KOR KW KWT KY CYM KZ KAZ LA LAO LB LBN LC LCA LI LIE LK LKA LR LBR LS LSO LT LTU LU LUX LV LVA \
            LY LBY MA MAR MC MCO MD MDA ME MNE MF MAF MG MDG MH MHL MK MKD ML MLI MM MMR MN MNG MO MAC MP MNP MQ MTQ \
            MR MRT MS MSR MT MLT MU MUS MV MDV MW MWI MX MEX MY MYS MZ MOZ NA NAM NC NCL NE NER NF NFK NG NGA NI NIC \
            NL NLD NO NOR NP NPL NR NRU NU NIU NZ NZL OM OMN PA PAN PE PER PF PYF PG PNG PH PHL PK PAK PL POL PM SPM \
            PN PCN PR PRI PS PSE PT PRT PW PLW PY PRY QA QAT RE REU RO ROU RS SRB RU RUS RW RWA SA SAU SB SLB SC SYC \
            SD SDN SE SWE SG SGP SH SHN SI SVN SJ SJM SK SVK SL SLE SM SMR SN SEN SO SOM SR SUR SS SSD ST STP SV SLV \
            SX SXM SY SYR SZ SWZ TC TCA TD TCD TF ATF TG TGO TH THA TJ TJK TK TKL TL TLS TM TKM TN TUN TO TON TR TUR \
            TT TTO TV TUV TW TWN TZ TZA UA UKR UG UGA UM UMI US USA UY URY UZ UZB VA VAT VC VCT VE VEN VG VGB VI VIR \
            VN VNM VU VUT WF WLF WS WSM XK XKX YE YEM YT MYT ZA ZAF ZM ZMB ZW ZWE
            """
        let codes = table.split(separator: " ").map(String.init)
        return Dictionary(uniqueKeysWithValues: stride(from: 0, to: codes.count - 1, by: 2).map { (codes[$0], codes[$0 + 1]) })
    }()

    private static let countriesByAlpha3: [String: String] = Dictionary(uniqueKeysWithValues: countries.map { ($1, $0) })
}

extension Storefront {
    /// An asynchronous sequence of storefronts.
    public struct Storefronts: AsyncSequence, Sendable {
        public typealias Element = Storefront
        let source: StoreStream<Element>

        public struct AsyncIterator: AsyncIteratorProtocol {
            var base: AsyncStream<Element>.Iterator
            public mutating func next() async -> Storefront? { await base.next() }
            public typealias Element = Storefront
        }

        public func makeAsyncIterator() -> Storefront.Storefronts.AsyncIterator {
            AsyncIterator(base: source.make().makeAsyncIterator())
        }
    }

    /// Storefront changes while the app runs, as the store provider reports them.
    public static var updates: Storefront.Storefronts { Storefronts(source: .live(StoreHub.storefronts)) }
}

// MARK: - Errors

/// An error from StoreKit.
public enum StoreKitError: Error {
    case unknown
    case userCancelled
    case networkError(URLError)
    case systemError(any Error)
    case notAvailableInStorefront
    case notEntitled
    case unsupported
    case invalidPresentationContext
}

extension StoreKitError: Sendable {}

extension StoreKitError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .unknown: "An unknown error occurred."
        case .userCancelled: "The user cancelled."
        case .networkError(let error): "A network error occurred: \(error.localizedDescription)"
        case .systemError(let error): "A system error occurred: \(error.localizedDescription)"
        case .notAvailableInStorefront: "The product isn't available in this country's store."
        case .notEntitled: "The app isn't entitled to do this."
        case .unsupported: "This isn't supported by the store provider."
        case .invalidPresentationContext: "There's nothing to present from."
        }
    }

    public var failureReason: String? { errorDescription }

    public var recoverySuggestion: String? {
        switch self {
        case .networkError: "Check the connection and try again."
        case .unsupported: "Set StoreProviders.current to a provider that supports it."
        default: nil
        }
    }
}

// MARK: - Messages

/// Something the store wants to show the user, such as a billing issue.
public struct Message: Sendable {
    /// What a message is about.
    public struct Reason: RawRepresentable, Equatable, Hashable, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let generic = Message.Reason(rawValue: 0)
        public static let priceIncreaseConsent = Message.Reason(rawValue: 1)
        public static let billingIssue = Message.Reason(rawValue: 2)
        public static let winBackOffer = Message.Reason(rawValue: 3)
        public typealias RawValue = Int
    }

    public let reason: Message.Reason
    let id: UUID

    /// A message, for store providers to post with `StoreProviders.post(_:)`.
    public init(reason: Message.Reason) {
        self.reason = reason
        id = UUID()
    }
}

extension Message: Equatable {
    public static func == (lhs: Message, rhs: Message) -> Bool { lhs.id == rhs.id }
}

extension Message: Hashable {
    public func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

extension Message {
    /// Shows the message through the store provider.
    @MainActor public func display(in scene: UIWindowScene) throws {
        try StoreProviders.current.display(self, in: scene)
    }
}

extension Message {
    /// An asynchronous sequence of messages.
    public struct Messages: AsyncSequence, Sendable {
        public typealias Element = Message
        let source: StoreStream<Element>

        public struct AsyncIterator: AsyncIteratorProtocol {
            var base: AsyncStream<Element>.Iterator
            public mutating func next() async -> Message.Messages.Element? { await base.next() }
            public typealias Element = Message.Messages.Element
        }

        public func makeAsyncIterator() -> Message.Messages.AsyncIterator {
            AsyncIterator(base: source.make().makeAsyncIterator())
        }
    }

    /// The messages the store provider posts; those posted before anything listens wait for the first listener.
    public static var messages: Message.Messages { Messages(source: .live(StoreHub.messages)) }
}

extension Message.Reason {
    public var localizedDescription: String {
        switch self {
        case .priceIncreaseConsent: "A subscription's price is going up"
        case .billingIssue: "There's a problem with your payment method"
        case .winBackOffer: "An offer to come back to a subscription"
        default: "A message from the store"
        }
    }
}

// MARK: - App transaction

/// The app's own purchase: who bought which version, when.
public struct AppTransaction: Sendable, StoreSignedValue {
    /// What kind of store the app was bought from.
    public struct StoreType: RawRepresentable, Equatable, Hashable, Sendable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let consumer = AppTransaction.StoreType(rawValue: "CONSUMER")
        public static let education = AppTransaction.StoreType(rawValue: "EDUCATION")
        public static let enterprise = AppTransaction.StoreType(rawValue: "ENTERPRISE")
        public typealias RawValue = String
    }

    public let appID: UInt64?
    public let appVersion: String
    public let appVersionID: UInt64?
    public let bundleID: String
    public let environment: AppStore.Environment
    public let originalAppVersion: String
    public let originalPurchaseDate: Date
    public let originalPlatform: AppStore.Platform
    public let preorderDate: Date?
    public let deviceVerification: Data
    public let deviceVerificationNonce: UUID
    public let signedDate: Date
    public let storeType: AppTransaction.StoreType
    let appTransactionIDStorage: String
    let revocationDateStorage: Date?
    var signature = JSONWebSignature()

    /// An app transaction, for store providers.
    public init(bundleID: String, appVersion: String, originalAppVersion: String, originalPurchaseDate: Date,
                appTransactionID: String = "", appID: UInt64? = nil, appVersionID: UInt64? = nil,
                environment: AppStore.Environment = .production, originalPlatform: AppStore.Platform = .iOS,
                preorderDate: Date? = nil, revocationDate: Date? = nil, storeType: AppTransaction.StoreType = .consumer,
                signedDate: Date = Date(), deviceVerification: Data = Data(), deviceVerificationNonce: UUID = UUID()) {
        self.bundleID = bundleID
        self.appVersion = appVersion
        self.originalAppVersion = originalAppVersion
        self.originalPurchaseDate = originalPurchaseDate
        self.appID = appID
        self.appVersionID = appVersionID
        self.environment = environment
        self.originalPlatform = originalPlatform
        self.preorderDate = preorderDate
        self.storeType = storeType
        self.signedDate = signedDate
        self.deviceVerification = deviceVerification
        self.deviceVerificationNonce = deviceVerificationNonce
        appTransactionIDStorage = appTransactionID
        revocationDateStorage = revocationDate
    }

    /// The app transaction with `signature` attached.
    public func signed(_ signature: JSONWebSignature) -> AppTransaction {
        var copy = self
        copy.signature = signature
        return copy
    }

    /// The app's bundle, with the first time StoreKit was asked as the purchase date.
    static func fromBundle(environment: AppStore.Environment = .production) -> AppTransaction {
        let info = Bundle.main.infoDictionary ?? [:]
        let build = info["CFBundleVersion"] as? String ?? info["CFBundleShortVersionString"] as? String ?? "1"
        return AppTransaction(bundleID: Bundle.main.bundleIdentifier ?? "", appVersion: build, originalAppVersion: build,
                              originalPurchaseDate: StoreDefaults.firstLaunch,
                              appTransactionID: StoreDefaults.deviceVerificationID.uuidString, environment: environment)
    }

    public var appTransactionID: String { appTransactionIDStorage }
    @available(*, deprecated, message: "Use the originalPlatform property instead.")
    public var originalPlatformStringRepresentation: String { originalPlatform.rawValue }
    public var revocationDate: Date? { revocationDateStorage }
    @available(*, deprecated, message: "Use the storeType property instead.")
    public var storeTypeStringRepresentation: String { storeType.rawValue }

    /// The app transaction as JSON: the signed payload when there is one.
    public var jsonRepresentation: Data {
        if !signature.payloadData.isEmpty { return signature.payloadData }
        return payloadJSON()
    }

    func payloadJSON() -> Data {
        var object: [String: Any] = [
            "bundleId": bundleID, "applicationVersion": appVersion, "originalApplicationVersion": originalAppVersion,
            "originalPurchaseDate": originalPurchaseDate.millisecondsSince1970, "receiptType": environment.rawValue,
            "originalPlatform": originalPlatform.rawValue, "signedDate": signedDate.millisecondsSince1970,
            "appTransactionId": appTransactionIDStorage, "storeType": storeType.rawValue,
        ]
        if let appID { object["appAppleId"] = appID }
        if let appVersionID { object["versionExternalIdentifier"] = appVersionID }
        if let preorderDate { object["preorderDate"] = preorderDate.millisecondsSince1970 }
        return (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])) ?? Data()
    }

    /// Every app transaction the user has (one per app they bought this one with).
    public static var all: AppTransaction.AppTransactions {
        AppTransactions(source: .snapshot { await StoreProviders.current.appTransactions() })
    }

    /// The app transaction, from the store provider.
    public static var shared: VerificationResult<AppTransaction> {
        get async throws { try await StoreProviders.current.appTransaction(refresh: false) }
    }

    /// The app transaction, fetched again.
    public static func refresh() async throws -> VerificationResult<AppTransaction> {
        try await StoreProviders.current.appTransaction(refresh: true)
    }
}

extension AppTransaction {
    /// An asynchronous sequence of app transactions.
    public struct AppTransactions: AsyncSequence, Sendable {
        public typealias Element = VerificationResult<AppTransaction>
        let source: StoreStream<Element>

        public struct AsyncIterator: AsyncIteratorProtocol {
            var base: AsyncStream<Element>.Iterator
            public mutating func next() async -> VerificationResult<AppTransaction>? { await base.next() }
            public typealias Element = VerificationResult<AppTransaction>
        }

        public func makeAsyncIterator() -> AppTransaction.AppTransactions.AsyncIterator {
            AsyncIterator(base: source.make().makeAsyncIterator())
        }
    }
}

extension AppTransaction: Equatable {
    public static func == (lhs: AppTransaction, rhs: AppTransaction) -> Bool {
        lhs.jsonRepresentation == rhs.jsonRepresentation && lhs.signature == rhs.signature
    }
}

extension AppTransaction: Hashable {
    public func hash(into hasher: inout Hasher) {
        hasher.combine(jsonRepresentation)
        hasher.combine(signature)
    }
}

extension AppTransaction: CustomDebugStringConvertible {
    public var debugDescription: String { String(decoding: jsonRepresentation, as: UTF8.self) }
}
