@testable import AppIntents
import Foundation
import Testing

@Suite struct CustomValueJourneyTests {
    private struct ShelfCode: _IntentValue, Hashable, Sendable {
        let number: Int
    }

    @Test func genericValuesKeepDefaultsUntilExplicitlyChangedWithoutResolverConversions() {
        func check<T: _IntentValue & Sendable & Equatable>(_ initial: T, _ replacement: T)
        where T.Specification == EmptyResolverSpecification<T>, T.UnwrappedType == T {
            let resolvers = T.defaultResolverSpecification
            let parameter = IntentParameter<T>(title: "Code", default: initial)
            #expect(Array(resolvers).isEmpty && parameter._resolvers.isEmpty)
            #expect(parameter.valueState == .unset && parameter.wrappedValue == initial)
            parameter.wrappedValue = replacement
            #expect(parameter.valueState == .set(replacement) && parameter.defaultValue == initial)
        }
        check(ShelfCode(number: 5), ShelfCode(number: 6))
    }
}
