import Foundation
import UIKit
import UIKitPlatform

/// AgeRangeService on Google Play's Age Signals API, through AndroidKit's AgeSignals bridge, the default
/// `AgeRangeService.provider`. It answers when the app's Gradle dependencies have `com.google.android.play:age-signals`.
/// Otherwise requests throw `AgeRangeService.Error.notAvailable`, and no age features apply.
///
/// - `requestAgeRange` asks the user, over the activity, to share their age signals. When they do, Play's age range
///   is reported against the app's age gates, as iOS reports it: the lower bound is the highest gate at or under
///   Play's lower bound, and the upper bound is one under the lowest gate above Play's upper bound, so a range that
///   straddles a gate is reported as the wider one. A refusal is `.declinedSharing`, and an account that still has
///   to verify its age throws `.declinedOnboarding`.
/// - `isEligibleForAgeFeatures` is whether Play says any age feature applies to the user, and
///   `requiredRegulatoryFeatures` has `.declaredAgeRangeRequired` when sharing is mandatory for them.
/// - Age Signals has nothing like the significant update acknowledgment, which throws `.notAvailable`.
public final class PlayAgeSignalsProvider: AgeRangeProvider, @unchecked Sendable {
    /// Age Signals' `AgeSignalsStatus` values.
    enum SharingStatus: Int {
        case unspecified = 0, shared = 1, notShared = 2, verificationRequired = 3
    }

    /// Age Signals' `ApplicableAgeFeature.MANDATORY_SHARING`.
    static let mandatorySharing = 1
    /// Age Signals' `NETWORK_ERROR` and `CLIENT_TRANSIENT_ERROR`.
    static let networkErrors: Set<Int> = [-3, -8]
    /// Age Signals' `APP_NOT_OWNED`.
    static let appNotOwned = -9

    private let libraries: @Sendable () -> (any PlayLibraryService)?

    public convenience init() {
        self.init(libraries: { PlayLibraries.current })
    }

    package init(libraries: @escaping @Sendable () -> (any PlayLibraryService)?) {
        self.libraries = libraries
    }

    @MainActor public func requestAgeRange(ageGates: [Int], in viewController: UIViewController) async throws -> AgeRangeService.Response {
        let access = try await ask("access")
        switch SharingStatus(rawValue: access["status"]?.int ?? 0) {
        case .shared: break
        case .notShared: return .declinedSharing
        case .verificationRequired: throw AgeRangeService.Error.declinedOnboarding
        case .unspecified, nil: throw AgeRangeService.Error.notAvailable
        }
        let signals = try await ask("check")
        return .sharing(range: Self.range(lower: signals["ageLower"]?.int, upper: signals["ageUpper"]?.int, gates: ageGates))
    }

    public var isEligibleForAgeFeatures: Bool {
        get async throws { try await !features().isEmpty }
    }

    public var requiredRegulatoryFeatures: Set<AgeRangeService.RegulatoryFeature> {
        get async throws { try await features().contains(Self.mandatorySharing) ? [.declaredAgeRangeRequired] : [] }
    }

    /// Play's range against the app's ascending age gates.
    static func range(lower: Int?, upper: Int?, gates: [Int]) -> AgeRangeService.AgeRange {
        let lowerBound = lower.flatMap { age in gates.last { $0 <= age } }
        let upperBound = upper.flatMap { age in gates.first { $0 > age }.map { $0 - 1 } }
        return AgeRangeService.AgeRange(lowerBound: lowerBound, upperBound: upperBound)
    }

    /// Play's applicable age features, none without the library.
    private func features() async throws -> [Int] {
        guard let service = libraries(), service.isAvailable("AgeSignals") else { return [] }
        return try await ask("features")["features"]?.array?.compactMap(\.int) ?? []
    }

    private func ask(_ operation: String) async throws -> [String: PlayJSON] {
        guard let service = libraries(), service.isAvailable("AgeSignals") else { throw AgeRangeService.Error.notAvailable }
        switch await service.call("AgeSignals", operation) {
        case .succeeded(let answer): return answer
        case .cancelled: throw AgeRangeService.Error.declinedOnboarding
        case .failed(let code, _) where Self.networkErrors.contains(code): throw AgeRangeService.Error.network
        case .failed(let code, _) where code == Self.appNotOwned: throw AgeRangeService.Error.invalidAccount
        case .failed, .unavailable: throw AgeRangeService.Error.notAvailable
        }
    }
}
