import DeclaredAgeRange
import Foundation
import Testing
import UIKit
import UIKitPlatform

/// AgeRangeService on Google Play's Age Signals API.
@Suite(.sharedState) @MainActor struct PlayAgeSignalsTests {
    private func play(status: Int, ageLower: Int? = nil, ageUpper: Int? = nil) -> FakePlayLibraries {
        let play = FakePlayLibraries(available: ["AgeSignals"])
        play.answer("AgeSignals", "access", with: .succeeded(["status": .number(Double(status))]))
        var signals: [String: PlayJSON] = [:]
        if let ageLower { signals["ageLower"] = .number(Double(ageLower)) }
        if let ageUpper { signals["ageUpper"] = .number(Double(ageUpper)) }
        play.answer("AgeSignals", "check", with: .succeeded(signals))
        return play
    }

    private func request(_ play: FakePlayLibraries?, gates: [Int] = [13, 18]) async throws -> AgeRangeService.Response {
        try await PlayAgeSignalsProvider(libraries: { play }).requestAgeRange(ageGates: gates, in: UIViewController())
    }

    @Test func aSharedRangeIsReportedAgainstTheAgeGates() async throws {
        #expect(try await request(play(status: 1, ageLower: 13, ageUpper: 15)) == .sharing(range: .init(lowerBound: 13, upperBound: 17)))
        #expect(try await request(play(status: 1, ageLower: 18)) == .sharing(range: .init(lowerBound: 18, upperBound: nil)))
        #expect(try await request(play(status: 1, ageLower: 0, ageUpper: 12)) == .sharing(range: .init(lowerBound: nil, upperBound: 12)))
        // A range across a gate is reported as the wider one.
        #expect(try await request(play(status: 1, ageLower: 16, ageUpper: 20)) == .sharing(range: .init(lowerBound: 13, upperBound: nil)))
    }

    @Test func theUsersConsentIsAskedBeforeTheRangeIsRead() async throws {
        let play = play(status: 1, ageLower: 18)
        _ = try await request(play)
        #expect(play.calls.map(\.operation) == ["access", "check"])
    }

    @Test func aRefusalIsDeclinedSharing() async throws {
        let play = play(status: 2)
        #expect(try await request(play) == .declinedSharing)
        #expect(play.calls.map(\.operation) == ["access"])
    }

    @Test func anAccountThatMustVerifyHasntFinishedOnboarding() async {
        await #expect(throws: AgeRangeService.Error.declinedOnboarding) { try await request(play(status: 3)) }
    }

    @Test func playsErrorsBecomeAgeRangeErrors() async {
        let play = FakePlayLibraries(available: ["AgeSignals"])
        for (code, expected) in [(-3, AgeRangeService.Error.network), (-9, .invalidAccount), (-1, .notAvailable)] {
            play.answer("AgeSignals", "access", with: .failed(code: code, message: "Play said \(code)"))
            await #expect(throws: expected, "code \(code)") { try await request(play) }
        }
    }

    @Test func mandatorySharingRequiresTheAgeRange() async throws {
        let play = FakePlayLibraries(available: ["AgeSignals"])
        play.answer("AgeSignals", "features", with: .succeeded(["features": [1]]))
        let provider = PlayAgeSignalsProvider(libraries: { play })
        #expect(try await provider.isEligibleForAgeFeatures)
        #expect(try await provider.requiredRegulatoryFeatures == [.declaredAgeRangeRequired])
        play.answer("AgeSignals", "features", with: .succeeded(["features": []]))
        #expect(try await !provider.isEligibleForAgeFeatures)
        #expect(try await provider.requiredRegulatoryFeatures.isEmpty)
    }

    @Test func withoutTheAgeSignalsLibraryAgeRangesArentAvailable() async {
        for play in [FakePlayLibraries(available: []), nil] {
            await #expect(throws: AgeRangeService.Error.notAvailable) { try await request(play) }
        }
    }

    @Test func withoutTheAgeSignalsLibraryNoAgeFeaturesApply() async throws {
        for play in [FakePlayLibraries(available: []), nil] {
            let provider = PlayAgeSignalsProvider(libraries: { play })
            #expect(try await !provider.isEligibleForAgeFeatures)
            #expect(try await provider.requiredRegulatoryFeatures.isEmpty)
        }
    }

    @Test func theDefaultAsksPlay() {
        #expect(AgeRangeService.provider is PlayAgeSignalsProvider)
    }
}
