import Foundation
import UIKitPlatform

/// Remote notifications on Firebase Cloud Messaging, through AndroidKit's Messaging bridge, the default
/// `RemotePush.provider`. It works when the app's Gradle dependencies have `com.google.firebase:firebase-messaging`
/// and the app has a Firebase project (its `google-services.json` values as resources, or the Google Services
/// Gradle plugin in `GRADLE_EXTRA`); otherwise registering fails with an error that says what's missing.
///
/// The device token is FCM's registration token as UTF-8 bytes: the app's server sends to it with FCM's API, not
/// APNs. A new token (FCM rotates them) goes to the app delegate's
/// `application(_:didRegisterForRemoteNotificationsWithDeviceToken:)` again, as a new registration would. Each
/// message goes to `RemotePush.receive(_:)`, which turns it into APNs-style user info for the app delegate and the
/// notification center. While the app isn't running, FCM shows a message's notification part itself, and data
/// messages wait in the process for the provider to start listening.
public final class FirebaseRemotePushProvider: RemotePushProvider, @unchecked Sendable {
    private let libraries: @Sendable () -> (any PlayLibraryService)?
    private let deliver: @Sendable (RemotePushMessage) -> Void
    private let lock = NSLock()
    private var registration: ((Result<Data, any Error>) -> Void)?
    private var listening = false

    public convenience init() {
        self.init(libraries: { PlayLibraries.current }, deliver: { RemotePush.receive($0) })
    }

    package init(libraries: @escaping @Sendable () -> (any PlayLibraryService)?,
                 deliver: @escaping @Sendable (RemotePushMessage) -> Void) {
        self.libraries = libraries
        self.deliver = deliver
    }

    /// Starts handing FCM's messages to the app, if the bridge is there. Registering starts it too.
    public func startReceiving() {
        guard let service = libraries(), service.isAvailable("Messaging") else { return }
        let start = lock.withLock { () -> Bool in
            defer { listening = true }
            return !listening
        }
        guard start else { return }
        service.observe("Messaging") { [weak self] event in self?.handle(event) }
    }

    public func register(completion: @escaping (Result<Data, any Error>) -> Void) {
        guard let service = libraries(), service.isAvailable("Messaging") else {
            completion(.failure(Self.error(
                "Firebase Cloud Messaging isn't in the app, or has no Firebase project: add com.google.firebase:firebase-messaging to its Gradle dependencies and its google-services.json values")))
            return
        }
        startReceiving()
        service.call("Messaging", "token", arguments: [:]) { [weak self] outcome in
            switch outcome {
            case .succeeded(let answer):
                guard let token = answer["token"]?.string, !token.isEmpty else {
                    completion(.failure(Self.error("FCM gave no token")))
                    return
                }
                self?.lock.withLock { self?.registration = completion }
                completion(.success(Data(token.utf8)))
            case .failed(_, let message): completion(.failure(Self.error(message)))
            case .cancelled: completion(.failure(Self.error("cancelled")))
            case .unavailable(let message): completion(.failure(Self.error(message)))
            }
        }
    }

    public func unregister() {
        lock.withLock { registration = nil }
        libraries()?.call("Messaging", "deleteToken", arguments: [:]) { _ in }
    }

    private func handle(_ event: [String: PlayJSON]) {
        switch event["type"]?.string {
        case "message":
            var data: [String: String] = [:]
            for (key, value) in event["data"]?.object ?? [:] { data[key] = value.string }
            let notification = event["notification"]?.object.map { parts in
                RemotePushMessage.Notification(title: parts["title"]?.string, body: parts["body"]?.string,
                                               sound: parts["sound"]?.string, tag: parts["tag"]?.string,
                                               clickAction: parts["clickAction"]?.string)
            }
            deliver(RemotePushMessage(data: data, notification: notification, messageID: event["messageID"]?.string))
        case "token":
            guard let token = event["token"]?.string, !token.isEmpty,
                  let registration = lock.withLock({ registration }) else { return }
            registration(.success(Data(token.utf8)))
        default:
            break
        }
    }

    private static func error(_ message: String) -> NSError {
        NSError(domain: NSCocoaErrorDomain, code: 3010, userInfo: [NSLocalizedDescriptionKey: "Remote notifications aren't available: " + message])
    }
}
