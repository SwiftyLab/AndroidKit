import Foundation
import UIKitPlatform

/// Network slices for the app's traffic, over Android 13's prioritized cellular networks: gaming, communication and
/// mission-critical apps get a network with `NET_CAPABILITY_PRIORITIZE_LATENCY`, streaming one with
/// `NET_CAPABILITY_PRIORITIZE_BANDWIDTH`, and the app's traffic goes over it (`bindProcessToNetwork`) until
/// `disableSlicing()`. On Android 14 and later a latency slice the carrier sells as a premium capability is bought
/// first, with the carrier's own prompt. Below Android 13 there are no slices: no categories, and activating one throws
/// `ENOTSUP`.
public final class CTSlicingManager: @unchecked Sendable {
    public static let shared = CTSlicingManager()

    private let lock = NSLock()
    private var active: CTSlicingManager.Slice?
    private let service: () -> (any NetworkSlicingService)?

    private init() { service = { NetworkServices.slicing } }

    init(service: @escaping () -> (any NetworkSlicingService)?) { self.service = service }

    /// The categories the carrier offers the app now, as far as Android says: those of the slice the app holds, and on
    /// Android 14 and later the latency slice it can buy. Empty below Android 13.
    public final var availableSliceAppCategories: [CTSlicingManager.AppCategory] {
        get async throws {
            guard let kinds = service()?.availableSlices() else { return [] }
            var categories = Set(AppCategory.allCases.filter { kinds.contains(Self.kind(of: $0)) })
            if let active = lock.withLock({ active }) { categories.insert(active.appCategory) }
            return AppCategory.allCases.filter { categories.contains($0) }
        }
    }

    /// The slice carrying the app's traffic, if one is active.
    public final var activeSlices: [CTSlicingManager.Slice] {
        get async throws { lock.withLock { active.map { [$0] } ?? [] } }
    }

    /// Asks the carrier for the category's slice and routes the app's traffic over it. Throws in `NSPOSIXErrorDomain`:
    /// `ENOTSUP` without network slicing, `ENETUNREACH` when the carrier gives no such network, `EPERM` when the app may
    /// not ask for it, and `ECANCELED` when the purchase of the slice was declined.
    public final func activatePreferredSliceForCategory(_ appCategory: CTSlicingManager.AppCategory) async throws {
        guard let service = service(), service.availableSlices() != nil else { throw Self.error(.unsupported, appCategory) }
        let result = await withCheckedContinuation { (continuation: CheckedContinuation<Result<String, NetworkSliceFailure>, Never>) in
            service.activate(Self.kind(of: appCategory)) { continuation.resume(returning: $0) }
        }
        switch result {
        case .success(let interfaceName):
            lock.withLock { active = Slice(appCategory: appCategory, trafficClass: nil, networkInterfaceName: interfaceName) }
        case .failure(let failure):
            throw Self.error(failure, appCategory)
        }
    }

    /// Lets go of the active slice; the app's traffic goes over the default network again.
    public final func disableSlicing() async throws {
        let had = lock.withLock { () -> Bool in
            defer { active = nil }
            return active != nil
        }
        if had { service()?.deactivate() }
    }

    static func kind(of category: AppCategory) -> NetworkSliceKind {
        category == .streaming ? .highBandwidth : .lowLatency
    }

    static func error(_ failure: NetworkSliceFailure, _ category: AppCategory) -> NSError {
        let (code, text): (Int32, String)
        switch failure {
        case .unsupported: (code, text) = (ENOTSUP, "This device has no network slicing")
        case .unavailable: (code, text) = (ENETUNREACH, "The carrier offers no network slice for \(category)")
        case .notPermitted: (code, text) = (EPERM, "The app may not ask for a network slice for \(category)")
        case .declined: (code, text) = (ECANCELED, "The network slice for \(category) was declined")
        }
        return NSError(domain: NSPOSIXErrorDomain, code: Int(code), userInfo: [NSLocalizedDescriptionKey: text])
    }
}

extension CTSlicingManager {
    /// The kind of app a slice is meant for.
    public enum AppCategory: Int, CaseIterable, Sendable, Hashable, CustomStringConvertible {
        case gaming = 6014
        case communication = 9000
        case streaming = 9001
        case missionCritical = 9500

        public var description: String {
            switch self {
            case .gaming: return "gaming"
            case .communication: return "communication"
            case .streaming: return "streaming"
            case .missionCritical: return "missionCritical"
            }
        }
    }

    /// A slice carrying the app's traffic.
    public struct Slice: Sendable, Equatable {
        public let appCategory: CTSlicingManager.AppCategory
        public let trafficClass: CTSlicingManager.TrafficClass?
        public let networkInterfaceName: String

        init(appCategory: CTSlicingManager.AppCategory, trafficClass: CTSlicingManager.TrafficClass?, networkInterfaceName: String) {
            self.appCategory = appCategory
            self.trafficClass = trafficClass
            self.networkInterfaceName = networkInterfaceName
        }
    }

    /// The kind of traffic a slice carries.
    public enum TrafficClass: CaseIterable, Sendable, Hashable, CustomStringConvertible {
        case any
        case background
        case responsiveData
        case avStreaming
        case responsiveAV
        case video
        case voice
        case signaling

        public var description: String {
            switch self {
            case .any: return "any"
            case .background: return "background"
            case .responsiveData: return "responsiveData"
            case .avStreaming: return "avStreaming"
            case .responsiveAV: return "responsiveAV"
            case .video: return "video"
            case .voice: return "voice"
            case .signaling: return "signaling"
            }
        }
    }
}
