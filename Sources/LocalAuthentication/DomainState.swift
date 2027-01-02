// The state of the device's authentication mechanisms: the biometric sensor and a digest of what's enrolled
// (Android doesn't list enrolments: see BiometricBridge.enrollmentState), and LAEnvironment over the same.

import Foundation
import UIKitPlatform

/// The state of the device's authentication mechanisms when it was read.
open class LADomainState: NSObject, @unchecked Sendable {
    private let biometryState: LADomainStateBiometry

    init(biometryType: LABiometryType, biometryHash: Data?) {
        biometryState = LADomainStateBiometry(biometryType: biometryType, stateHash: biometryHash)
        super.init()
    }

    /// The biometric sensor and what's enrolled.
    open var biometry: LADomainStateBiometry { biometryState }

    /// A digest of every mechanism's state: here the biometry's, as Android has no companions.
    open var stateHash: Data? { biometryState.stateHash }

    @available(Android, unavailable, message: "Not available on Android: there are no companion devices that unlock an Android device")
    open var companion: LADomainStateCompanion { fatalError("LocalAuthentication: Android has no companion devices") }
}

/// The biometric sensor and a digest of the enrolled biometrics.
open class LADomainStateBiometry: NSObject, @unchecked Sendable {
    private let type: LABiometryType
    private let digest: Data?

    init(biometryType: LABiometryType, stateHash: Data?) {
        type = biometryType
        digest = stateHash
        super.init()
    }

    /// The device's biometric sensor.
    open var biometryType: LABiometryType { type }

    /// A SHA-256 digest that stays the same while the set of enrolled strong biometrics does; nil with none
    /// enrolled. Android changes it when a biometric is enrolled or all are removed, not when one of several is.
    open var stateHash: Data? { digest }
}

/// The device's authentication mechanisms for the user, and observers told when they change. Android doesn't say
/// when they change, so observers are told when a read of `state` finds it different from the last one.
open class LAEnvironment: NSObject, @unchecked Sendable {
    private let authenticator: LAAuthenticator
    private let lock = NSLock()
    private var observers: [WeakObserver] = []
    private var lastState: LAEnvironment.State?

    private struct WeakObserver {
        weak var observer: (any LAEnvironment.Observer)?
    }

    init(authenticator: LAAuthenticator) {
        self.authenticator = authenticator
        super.init()
    }

    private static let current = LAEnvironment(authenticator: .system)

    /// The environment of the device's user.
    open class var currentUser: LAEnvironment { current }

    /// The mechanisms now. Reading it tells the observers if it changed since the last read.
    open var state: LAEnvironment.State {
        let type = authenticator.biometryType()
        let biometry: LAEnvironment.MechanismBiometry? = type == .none ? nil : {
            let enrolled = authenticator.failure(.biometrics)
            return MechanismBiometry(biometryType: type, isEnrolled: enrolled != .biometryNotEnrolled && enrolled != .biometryNotAvailable,
                                     isLockedOut: enrolled == .biometryLockout, stateHash: authenticator.enrollmentHash() ?? Data(),
                                     isUsable: enrolled == nil)
        }()
        let passwordSet = authenticator.failure(.passcode) == nil
        let made = State(biometry: biometry, userPassword: MechanismUserPassword(isSet: passwordSet))
        let (previous, toTell) = lock.withLock { () -> (State?, [any LAEnvironment.Observer]) in
            defer { lastState = made }
            observers.removeAll { $0.observer == nil }
            return (lastState, observers.compactMap(\.observer))
        }
        if let previous, previous != made {
            for observer in toTell { observer.environment(self, stateDidChangeFromOldState: previous) }
        }
        return made
    }

    /// Tells `observer` about changes until it's removed or released. It's held weakly.
    open func addObserver(_ observer: any LAEnvironment.Observer) {
        lock.withLock { observers.append(WeakObserver(observer: observer)) }
    }

    open func removeObserver(_ observer: any LAEnvironment.Observer) {
        lock.withLock { observers.removeAll { $0.observer == nil || $0.observer === observer } }
    }
}

extension LAEnvironment {
    /// What an object told about environment changes adopts.
    public protocol Observer: NSObjectProtocol {
        func environment(_ environment: LAEnvironment, stateDidChangeFromOldState oldState: LAEnvironment.State)
    }

    /// An authentication mechanism.
    open class Mechanism: NSObject, @unchecked Sendable {
        private let usable: Bool
        private let name: String
        private let icon: String

        init(isUsable: Bool, localizedName: String, iconSystemName: String) {
            usable = isUsable
            name = localizedName
            icon = iconSystemName
            super.init()
        }

        /// Whether it can be used now.
        open var isUsable: Bool { usable }
        /// Its name for the user.
        open var localizedName: String { name }
        /// The name of the symbol that stands for it.
        open var iconSystemName: String { icon }
    }

    /// The biometric sensor.
    open class MechanismBiometry: LAEnvironment.Mechanism, @unchecked Sendable {
        private let type: LABiometryType
        private let enrolled: Bool
        private let lockedOut: Bool
        private let digest: Data

        init(biometryType: LABiometryType, isEnrolled: Bool, isLockedOut: Bool, stateHash: Data, isUsable: Bool) {
            type = biometryType
            enrolled = isEnrolled
            lockedOut = isLockedOut
            digest = stateHash
            let (name, icon): (String, String) = switch biometryType {
            case .faceID: ("Face Unlock", "faceid")
            case .opticID: ("Iris Unlock", "opticid")
            default: ("Fingerprint", "touchid")
            }
            super.init(isUsable: isUsable, localizedName: name, iconSystemName: icon)
        }

        open var biometryType: LABiometryType { type }
        open var isEnrolled: Bool { enrolled }
        open var isLockedOut: Bool { lockedOut }
        /// What `LADomainStateBiometry.stateHash` is, or empty data with nothing enrolled.
        open var stateHash: Data { digest }
        /// Whether a built-in sensor can't be reached (a closed laptop lid): never on a phone.
        open var builtInSensorInaccessible: Bool { false }
    }

    /// A companion device. Android has none, so `LAEnvironment.State.companions` is always empty.
    open class MechanismCompanion: LAEnvironment.Mechanism, @unchecked Sendable {
        open var stateHash: Data? { nil }

        @available(Android, unavailable, message: "Not available on Android: there are no companion devices that unlock an Android device")
        open var type: LACompanionType { fatalError("LocalAuthentication: Android has no companion devices") }
    }

    /// The screen lock's PIN, pattern or password.
    open class MechanismUserPassword: LAEnvironment.Mechanism, @unchecked Sendable {
        private let passwordSet: Bool

        init(isSet: Bool) {
            passwordSet = isSet
            super.init(isUsable: isSet, localizedName: "Screen lock", iconSystemName: "lock")
        }

        /// Whether the device has one.
        open var isSet: Bool { passwordSet }
    }

    /// The mechanisms at one moment.
    open class State: NSObject, @unchecked Sendable, NSCopying {
        private let biometryMechanism: MechanismBiometry?
        private let password: MechanismUserPassword?

        init(biometry: MechanismBiometry?, userPassword: MechanismUserPassword?) {
            biometryMechanism = biometry
            password = userPassword
            super.init()
        }

        open var biometry: LAEnvironment.MechanismBiometry? { biometryMechanism }
        open var userPassword: LAEnvironment.MechanismUserPassword? { password }
        /// Android has no companion devices, so there are none.
        open var companions: [LAEnvironment.MechanismCompanion] { [] }
        open var allMechanisms: [LAEnvironment.Mechanism] { [biometryMechanism, password].compactMap { $0 } }

        open func copy(with zone: NSZone? = nil) -> Any { self }

        open override func isEqual(_ object: Any?) -> Bool {
            guard let other = object as? State else { return false }
            return biometryMechanism?.biometryType == other.biometryMechanism?.biometryType
                && biometryMechanism?.isEnrolled == other.biometryMechanism?.isEnrolled
                && biometryMechanism?.isLockedOut == other.biometryMechanism?.isLockedOut
                && biometryMechanism?.stateHash == other.biometryMechanism?.stateHash
                && password?.isSet == other.password?.isSet
        }

        open override var hash: Int {
            var hasher = Hasher()
            hasher.combine(biometryMechanism?.stateHash)
            hasher.combine(password?.isSet)
            return hasher.finalize()
        }
    }
}

extension LAEnvironment.Observer {
    public func environment(_ environment: LAEnvironment, stateDidChangeFromOldState oldState: LAEnvironment.State) {}
}
