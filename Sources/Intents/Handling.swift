// How an intents extension takes intents: the extension's principal class hands out a handler for each intent, and
// handlers resolve an intent's parameters with resolution results. Android has no Siri, so nothing asks: these are
// here so that an extension's code compiles, and so that an app or a test can call its handlers itself.

import Foundation

// MARK: Extensions

/// Gives the object that handles an intent.
public protocol INIntentHandlerProviding: NSObjectProtocol {
    /// The object that handles `intent`, or nil if the extension doesn't handle it.
    func handler(for intent: INIntent) -> Any?
}

/// The principal class of an intents extension, which hands out its handlers. Android loads no intents extension:
/// nothing makes one but the app itself.
open class INExtension: NSObject, INIntentHandlerProviding {
    public override init() {
        super.init()
    }

    /// Nil here: subclasses override it to return their handlers.
    open func handler(for intent: INIntent) -> Any? { nil }
}

// MARK: Resolution results

/// What a handler decided about one of an intent's parameters: it has a value, needs one, isn't needed, or isn't
/// supported. Subclasses add the outcomes with a value, such as `success(with:)`.
open class INIntentResolutionResult: NSObject, @unchecked Sendable {
    /// The outcome, for this module's tests and for code that reads a result back.
    enum Outcome: Equatable {
        case needsValue
        case notRequired
        case unsupported
        case success
        case disambiguation
        case confirmationRequired
    }

    var outcome: Outcome = .needsValue
    /// The resolved value, the value to confirm, or the values to choose from.
    var values: [Any] = []
    /// The raw value of the reason given with `unsupported(forReason:)` or `confirmationRequired(with:forReason:)`.
    var reason: Int?

    /// A result that needs a value. Results are made with the class methods; this initializer exists because they
    /// return `Self`.
    public required override init() {
        super.init()
    }

    static func make(_ outcome: Outcome, _ values: [Any] = [], reason: Int? = nil) -> Self {
        let result = self.init()
        result.outcome = outcome
        result.values = values
        result.reason = reason
        return result
    }

    /// The parameter needs a value from the user.
    open class func needsValue() -> Self { make(.needsValue) }

    /// The parameter isn't needed.
    open class func notRequired() -> Self { make(.notRequired) }

    /// The handler can't work with the parameter's value.
    open class func unsupported() -> Self { make(.unsupported) }
}

/// The resolution of a restaurant.
open class INRestaurantResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedRestaurant: INRestaurant) -> Self { make(.success, [resolvedRestaurant]) }

    open class func disambiguation(with restaurantsToDisambiguate: [INRestaurant]) -> Self {
        make(.disambiguation, restaurantsToDisambiguate)
    }

    open class func confirmationRequired(with restaurantToConfirm: INRestaurant?) -> Self {
        make(.confirmationRequired, restaurantToConfirm.map { [$0] } ?? [])
    }
}

/// The resolution of a restaurant booking's guest.
open class INRestaurantGuestResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedRestaurantGuest: INRestaurantGuest) -> Self {
        make(.success, [resolvedRestaurantGuest])
    }

    open class func disambiguation(with restaurantGuestsToDisambiguate: [INRestaurantGuest]) -> Self {
        make(.disambiguation, restaurantGuestsToDisambiguate)
    }

    open class func confirmationRequired(with restaurantGuestToConfirm: INRestaurantGuest?) -> Self {
        make(.confirmationRequired, restaurantGuestToConfirm.map { [$0] } ?? [])
    }
}

/// The resolution of a whole number, such as a party size.
open class INIntegerResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedValue: Int) -> Self { make(.success, [resolvedValue]) }

    public static func confirmationRequired(with valueToConfirm: Int?) -> Self {
        make(.confirmationRequired, valueToConfirm.map { [$0] } ?? [])
    }
}

/// The resolution of a date given as components, such as a booking's time.
open class INDateComponentsResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedDateComponents: DateComponents) -> Self {
        make(.success, [resolvedDateComponents])
    }

    open class func disambiguation(with dateComponentsToDisambiguate: [DateComponents]) -> Self {
        make(.disambiguation, dateComponentsToDisambiguate)
    }

    open class func confirmationRequired(with dateComponentsToConfirm: DateComponents?) -> Self {
        make(.confirmationRequired, dateComponentsToConfirm.map { [$0] } ?? [])
    }
}

/// The resolution of a string, such as a special request.
open class INStringResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedString: String) -> Self { make(.success, [resolvedString]) }

    open class func disambiguation(with stringsToDisambiguate: [String]) -> Self {
        make(.disambiguation, stringsToDisambiguate)
    }

    open class func confirmationRequired(with stringToConfirm: String?) -> Self {
        make(.confirmationRequired, stringToConfirm.map { [$0] } ?? [])
    }
}
