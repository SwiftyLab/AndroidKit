import Foundation
import UIKit
import UIKitPlatform

/// What answers AgeRangeService on Android. The default, `PlayAgeSignalsProvider`, uses Google Play's Age Signals API
/// when the app's Gradle dependencies have its library, and throws `AgeRangeService.Error.notAvailable` otherwise.
/// Set `AgeRangeService.provider` to use another service.
public protocol AgeRangeProvider: AnyObject, Sendable {
    /// The user's age range against the given age gates (ascending), asking them in `viewController` if the
    /// service asks.
    @MainActor func requestAgeRange(ageGates: [Int], in viewController: UIViewController) async throws -> AgeRangeService.Response

    /// Whether age-related rules apply to the user (their region's laws, their account). False by default.
    var isEligibleForAgeFeatures: Bool { get async throws }

    /// The rules the app has to follow for the user. None by default.
    var requiredRegulatoryFeatures: Set<AgeRangeService.RegulatoryFeature> { get async throws }

    /// Tells the user, or asks their guardian, about a significant change to the app. Throws
    /// `AgeRangeService.Error.notAvailable` by default.
    @MainActor func showSignificantUpdateAcknowledgment(in windowScene: UIWindowScene, updateDescription: String) async throws
}

extension AgeRangeProvider {
    public var isEligibleForAgeFeatures: Bool {
        get async throws { false }
    }

    public var requiredRegulatoryFeatures: Set<AgeRangeService.RegulatoryFeature> {
        get async throws { [] }
    }

    @MainActor public func showSignificantUpdateAcknowledgment(in windowScene: UIWindowScene, updateDescription: String) async throws {
        throw AgeRangeService.Error.notAvailable
    }
}

/// Age ranges are never available.
public final class UnavailableAgeRangeProvider: AgeRangeProvider {
    public init() {}
    @MainActor public func requestAgeRange(ageGates: [Int], in viewController: UIViewController) async throws -> AgeRangeService.Response {
        throw AgeRangeService.Error.notAvailable
    }
}

/// Asks for the user's age range, as declared by them or their guardian, from the `AgeRangeProvider` installed.
public struct AgeRangeService: Sendable {
    public static let shared = AgeRangeService()

    /// The age range service. AndroidKit only: `PlayAgeSignalsProvider` by default.
    public static var provider: any AgeRangeProvider {
        get { lock.withLock { storage } }
        set { lock.withLock { storage = newValue } }
    }
    nonisolated(unsafe) private static var storage: any AgeRangeProvider = PlayAgeSignalsProvider()
    private static let lock = NSLock()

    public enum Error: Swift.Error, Hashable, Sendable, LocalizedError {
        /// The age gates are invalid: none, not ascending, or not apart enough.
        case invalidRequest
        /// The service isn't available on this device (the default on Android).
        case notAvailable
        /// The user's account can't share an age range (none signed in, or one that isn't allowed to).
        case invalidAccount
        /// The user didn't finish setting up age sharing.
        case declinedOnboarding
        /// The service couldn't be reached.
        case network

        public var errorDescription: String? {
            switch self {
            case .invalidRequest: "The age range request is invalid."
            case .notAvailable: "Age ranges aren't available on this device."
            case .invalidAccount: "This account can't share an age range."
            case .declinedOnboarding: "Age range sharing wasn't set up."
            case .network: "The age range service couldn't be reached."
            }
        }
    }

    /// Who declared the age range, or how it was confirmed.
    public enum AgeRangeDeclaration: Hashable, Sendable {
        case selfDeclared
        case guardianDeclared
        @available(*, deprecated, renamed: "confirmed")
        case checkedByOtherMethod
        @available(*, deprecated, renamed: "confirmed")
        case guardianCheckedByOtherMethod
        @available(*, deprecated, renamed: "confirmed")
        case governmentIDChecked
        @available(*, deprecated, renamed: "confirmed")
        case guardianGovernmentIDChecked
        @available(*, deprecated, renamed: "confirmed")
        case paymentChecked
        @available(*, deprecated, renamed: "confirmed")
        case guardianPaymentChecked
        /// Checked by the service, for example against an ID or a payment method.
        case confirmed
    }

    /// The parental controls a guardian has turned on for the user.
    public struct ParentalControls: OptionSet, Hashable, Sendable {
        public typealias RawValue = Int
        public typealias Element = AgeRangeService.ParentalControls
        public typealias ArrayLiteralElement = AgeRangeService.ParentalControls

        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }

        /// Who the user may communicate with is limited.
        public static let communicationLimits = ParentalControls(rawValue: 1 << 0)
        /// A guardian approves significant changes to the app.
        @available(*, deprecated, message: "Use requiredRegulatoryFeatures to check for significantAppChangeRequiresParentalConsent instead")
        public static let significantAppChangeApprovalRequired = ParentalControls(rawValue: 1 << 1)

        /// The names of the controls that are on.
        public var description: String {
            var names: [String] = []
            if contains(ParentalControls(rawValue: 1 << 0)) { names.append("communicationLimits") }
            if contains(ParentalControls(rawValue: 1 << 1)) { names.append("significantAppChangeApprovalRequired") }
            let rest = rawValue & ~0b11
            if rest != 0 { names.append("0x" + String(rest, radix: 16)) }
            return "[" + names.joined(separator: ", ") + "]"
        }
    }

    /// The range the user's age falls in. Either bound may be open.
    public struct AgeRange: Hashable, Sendable {
        public var lowerBound: Int?
        public var upperBound: Int?
        public var ageRangeDeclaration: AgeRangeDeclaration?
        /// The parental controls that are on, for a user with a guardian.
        public var activeParentalControls: ParentalControls

        public init(lowerBound: Int?, upperBound: Int?, ageRangeDeclaration: AgeRangeDeclaration? = nil,
                    activeParentalControls: ParentalControls = []) {
            self.lowerBound = lowerBound
            self.upperBound = upperBound
            self.ageRangeDeclaration = ageRangeDeclaration
            self.activeParentalControls = activeParentalControls
        }
    }

    /// A rule that a region's law sets for apps used by minors.
    public enum RegulatoryFeature: Hashable, Sendable {
        /// The app has to ask for the user's age range.
        case declaredAgeRangeRequired
        /// Significant app changes have to be told to an adult.
        case significantAppChangeRequiresAdultNotification
        /// Significant app changes need a guardian's consent.
        case significantAppChangeRequiresParentalConsent
    }

    public enum Response: Hashable, Sendable {
        case sharing(range: AgeRange)
        case declinedSharing
    }

    /// The user's age range against up to three age gates. Throws `Error.invalidRequest` for gates that aren't
    /// ascending, or are under 1, and whatever the provider throws (`Error.notAvailable` by default).
    @MainActor
    public func requestAgeRange(ageGates threshold1: Int, _ threshold2: Int? = nil, _ threshold3: Int? = nil,
                                in viewController: UIViewController) async throws -> Response {
        let gates = [threshold1] + [threshold2, threshold3].compactMap { $0 }
        guard gates.allSatisfy({ $0 >= 1 }), zip(gates, gates.dropFirst()).allSatisfy({ $0 < $1 }) else {
            throw Error.invalidRequest
        }
        return try await Self.provider.requestAgeRange(ageGates: gates, in: viewController)
    }

    /// Whether age-related rules apply to the user, as the provider says (false by default).
    public var isEligibleForAgeFeatures: Bool {
        get async throws { try await Self.provider.isEligibleForAgeFeatures }
    }

    /// The rules the app has to follow for the user, as the provider says (none by default).
    public var requiredRegulatoryFeatures: Set<AgeRangeService.RegulatoryFeature> {
        get async throws { try await Self.provider.requiredRegulatoryFeatures }
    }

    /// Has the provider tell the user, or ask their guardian, about a significant update described by
    /// `updateDescription`. Throws `Error.notAvailable` by default.
    @MainActor
    public func showSignificantUpdateAcknowledgment(in windowScene: UIWindowScene, updateDescription: String) async throws {
        try await Self.provider.showSignificantUpdateAcknowledgment(in: windowScene, updateDescription: updateDescription)
    }
}
