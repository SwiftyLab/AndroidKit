import Foundation
import UIKitPlatform

/// DCDevice's device tokens on Google's Play Integrity API, through AndroidKit's Integrity bridge, the default
/// `DCDevice.provider`. It's supported when the app's Gradle dependencies have `com.google.android.play:integrity`.
///
/// A token is a classic integrity token (a JWE) for a fresh nonce, as UTF-8 bytes. The app's server decrypts it, or
/// has Google decode it, and checks the verdicts, as it sends a DeviceCheck token to Apple. An app that isn't
/// distributed through Google Play names its Google Cloud project with the number under `PlayIntegrityCloudProjectNumber`
/// in its Info.plist.
public final class PlayIntegrityDeviceCheckProvider: DeviceCheckProvider, @unchecked Sendable {
    /// Play Integrity's `NETWORK_ERROR`, `TOO_MANY_REQUESTS`, `GOOGLE_SERVER_UNAVAILABLE` and `CLIENT_TRANSIENT_ERROR`,
    /// reported as `DCError.serverUnavailable`.
    static let transientErrors: Set<Int> = [-3, -8, -12, -17]
    /// `API_NOT_AVAILABLE`, `PLAY_STORE_NOT_FOUND`, `PLAY_STORE_ACCOUNT_NOT_FOUND`, `PLAY_SERVICES_NOT_FOUND`,
    /// `PLAY_STORE_VERSION_OUTDATED` and `PLAY_SERVICES_VERSION_OUTDATED`: the device can't give tokens.
    static let unsupportedErrors: Set<Int> = [-1, -2, -4, -6, -14, -15]

    private let libraries: @Sendable () -> (any PlayLibraryService)?
    private let cloudProjectNumber: @Sendable () -> Int64?

    public convenience init() {
        self.init(libraries: { PlayLibraries.current }, cloudProjectNumber: {
            switch Bundle.main.object(forInfoDictionaryKey: "PlayIntegrityCloudProjectNumber") {
            case let number as NSNumber: return number.int64Value
            case let text as String: return Int64(text)
            default: return nil
            }
        })
    }

    package init(libraries: @escaping @Sendable () -> (any PlayLibraryService)?, cloudProjectNumber: @escaping @Sendable () -> Int64?) {
        self.libraries = libraries
        self.cloudProjectNumber = cloudProjectNumber
    }

    public var isSupported: Bool { libraries()?.isAvailable("Integrity") ?? false }

    public func generateToken() async throws -> Data {
        guard let service = libraries(), service.isAvailable("Integrity") else { throw DCError(.featureUnsupported) }
        var arguments: [String: PlayJSON] = ["nonce": .string(Self.nonce())]
        if let number = cloudProjectNumber() { arguments["cloudProjectNumber"] = .number(Double(number)) }
        switch await service.call("Integrity", "token", arguments: arguments) {
        case .succeeded(let answer):
            guard let token = answer["token"]?.string, !token.isEmpty else { throw DCError(.unknownSystemFailure) }
            return Data(token.utf8)
        case .failed(let code, let message):
            Platforms.current?.log(.info, "DeviceCheck: Play Integrity gave no token (\(code)): \(message)")
            let kind: DCError.Code = Self.transientErrors.contains(code) ? .serverUnavailable
                : Self.unsupportedErrors.contains(code) ? .featureUnsupported : .unknownSystemFailure
            throw DCError(kind, userInfo: [NSLocalizedDescriptionKey: message, "PlayIntegrityErrorCode": code])
        case .cancelled, .unavailable:
            throw DCError(.featureUnsupported)
        }
    }

    /// 24 random bytes as web-safe base64 without padding (Play Integrity takes 16 to 500 characters).
    static func nonce() -> String {
        var generator = SystemRandomNumberGenerator()
        let bytes = Data((0..<24).map { _ in UInt8.random(in: .min ... .max, using: &generator) })
        return bytes.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
