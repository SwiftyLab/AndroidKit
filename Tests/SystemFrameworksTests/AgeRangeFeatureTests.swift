// lint-allow: description: the option set's description is the form iOS prints.
import DeclaredAgeRange
import Foundation
import SwiftUI
import Testing
import UIKit

/// A provider for a region whose law asks for parental consent.
final class RegulatedAgeRange: AgeRangeProvider, @unchecked Sendable {
    var acknowledged: [String] = []
    @MainActor func requestAgeRange(ageGates: [Int], in viewController: UIViewController) async throws -> AgeRangeService.Response {
        .sharing(range: .init(lowerBound: 13, upperBound: 15, ageRangeDeclaration: .guardianDeclared,
                              activeParentalControls: .communicationLimits))
    }
    var isEligibleForAgeFeatures: Bool { get async throws { true } }
    var requiredRegulatoryFeatures: Set<AgeRangeService.RegulatoryFeature> {
        get async throws { [.declaredAgeRangeRequired, .significantAppChangeRequiresParentalConsent] }
    }
    @MainActor func showSignificantUpdateAcknowledgment(in windowScene: UIWindowScene, updateDescription: String) async throws {
        acknowledged.append(updateDescription)
    }
}

/// A provider written before the newer requirements: their defaults apply.
final class MinimalAgeRange: AgeRangeProvider, @unchecked Sendable {
    @MainActor func requestAgeRange(ageGates: [Int], in viewController: UIViewController) async throws -> AgeRangeService.Response {
        .declinedSharing
    }
}

@Suite(.serialized, .sharedState) @MainActor struct AgeRangeFeatureTests {
    @Test func parentalControlsAreAnOptionSet() {
        var controls: AgeRangeService.ParentalControls = []
        #expect(controls.isEmpty)
        #expect(controls.description == "[]")
        controls.insert(.communicationLimits)
        #expect(controls.contains(.communicationLimits))
        #expect(controls.description == "[communicationLimits]")
        #expect(AgeRangeService.ParentalControls(rawValue: controls.rawValue) == controls)
        let range = AgeRangeService.AgeRange(lowerBound: 18, upperBound: nil)
        #expect(range.activeParentalControls.isEmpty)
    }

    @Test func newErrorsDescribeThemselves() {
        let errors: [AgeRangeService.Error] = [.invalidAccount, .declinedOnboarding, .network]
        #expect(Set(errors.compactMap(\.errorDescription)).count == 3)
        #expect(AgeRangeService.AgeRangeDeclaration.confirmed != .selfDeclared)
    }

    @Test func defaultsWithoutAProvider() async throws {
        let original = AgeRangeService.provider
        defer { AgeRangeService.provider = original }
        AgeRangeService.provider = UnavailableAgeRangeProvider()
        #expect(try await AgeRangeService.shared.isEligibleForAgeFeatures == false)
        #expect(try await AgeRangeService.shared.requiredRegulatoryFeatures.isEmpty)
        AgeRangeService.provider = MinimalAgeRange()
        #expect(try await AgeRangeService.shared.isEligibleForAgeFeatures == false)
    }

    @Test func aProviderAnswersTheFeatureQuestions() async throws {
        let original = AgeRangeService.provider
        defer { AgeRangeService.provider = original }
        let provider = RegulatedAgeRange()
        AgeRangeService.provider = provider
        #expect(try await AgeRangeService.shared.isEligibleForAgeFeatures)
        let features = try await AgeRangeService.shared.requiredRegulatoryFeatures
        #expect(features.contains(.significantAppChangeRequiresParentalConsent))
        #expect(!features.contains(.significantAppChangeRequiresAdultNotification))
        let response = try await AgeRangeService.shared.requestAgeRange(ageGates: 13, 16, in: UIViewController())
        guard case .sharing(range: let range) = response else {
            Issue.record("Not sharing: \(response)")
            return
        }
        #expect(range.activeParentalControls == .communicationLimits)
        #expect(range.ageRangeDeclaration == .guardianDeclared)
    }

    @Test func environmentActionsAskTheProvider() async throws {
        let original = AgeRangeService.provider
        defer { AgeRangeService.provider = original }
        AgeRangeService.provider = UnavailableAgeRangeProvider()
        let environment = EnvironmentValues()
        // No provider (or no window scene): not available.
        await #expect(throws: AgeRangeService.Error.self) { try await environment.requestAgeRange(ageGates: 18) }
        await #expect(throws: AgeRangeService.Error.self) {
            try await environment.showSignificantUpdateAcknowledgment(updateDescription: "New chat feature")
        }
    }
}
