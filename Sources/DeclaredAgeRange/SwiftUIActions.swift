// The SwiftUI side of DeclaredAgeRange, which iOS keeps in a cross-import overlay: the environment's
// `requestAgeRange` and `showSignificantUpdateAcknowledgment` actions. They ask the installed `AgeRangeProvider`,
// in the foreground window scene.

#if canImport(SwiftUI)
import SwiftUI

/// The foreground scene with a window, and the view controller on top of its key window.
@MainActor private func _activeScene() throws -> (scene: UIWindowScene, top: UIViewController) {
    // `_running`, not `shared`: before `UIApplicationMain` (in tests) there's simply no scene.
    let scenes = (UIApplication._running?.connectedScenes ?? []).compactMap { $0 as? UIWindowScene }
    let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
    guard let scene, let window = scene.keyWindow ?? scene.windows.first, var top = window.rootViewController else {
        throw AgeRangeService.Error.notAvailable
    }
    while let presented = top.presentedViewController { top = presented }
    return (scene, top)
}

/// Asks for the user's age range: the environment's `requestAgeRange`.
public struct DeclaredAgeRangeAction: Sendable {
    init() {}

    /// The user's age range against up to three age gates, as `AgeRangeService.requestAgeRange` answers it over the
    /// app's foreground window.
    public func callAsFunction(ageGates threshold1: Int, _ threshold2: Int? = nil, _ threshold3: Int? = nil) async throws
        -> AgeRangeService.Response {
        try await Self.request(threshold1, threshold2, threshold3)
    }

    @MainActor private static func request(_ threshold1: Int, _ threshold2: Int?, _ threshold3: Int?) async throws
        -> AgeRangeService.Response {
        let top = try _activeScene().top
        return try await AgeRangeService.shared.requestAgeRange(ageGates: threshold1, threshold2, threshold3, in: top)
    }
}

/// Tells the user about a significant update: the environment's `showSignificantUpdateAcknowledgment`.
public struct SignificantUpdateAction: Sendable {
    init() {}

    /// Has the provider acknowledge the update described by `updateDescription`, in the app's foreground scene.
    public func callAsFunction(updateDescription: String) async throws {
        try await Self.show(updateDescription)
    }

    @MainActor private static func show(_ description: String) async throws {
        let scene = try _activeScene().scene
        try await AgeRangeService.shared.showSignificantUpdateAcknowledgment(in: scene, updateDescription: description)
    }
}

extension EnvironmentValues {
    /// Asks for the user's age range.
    public var requestAgeRange: DeclaredAgeRangeAction { DeclaredAgeRangeAction() }

    /// Tells the user, or their guardian, about a significant update.
    public var showSignificantUpdateAcknowledgment: SignificantUpdateAction { SignificantUpdateAction() }
}
#endif
