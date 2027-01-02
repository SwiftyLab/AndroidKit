import Contacts
import Foundation
import UIKitPlatform

/// Gets placemarks, or an error (a `CLError`).
public typealias CLGeocodeCompletionHandler = ([CLPlacemark]?, (any Error)?) -> Void

/// Turns coordinates into addresses and addresses into coordinates, on Android's `android.location.Geocoder`.
///
/// One request runs at a time: starting another cancels the one in progress, whose completion gets
/// `CLError.geocodeCanceled`. Completions run on the main thread. Finding nothing is `CLError.geocodeFoundNoResult`;
/// no geocoder on the device, or no network, is `CLError.network`.
///
/// The `async` forms call the completion-handler forms, so a subclass that overrides those (a test double, say)
/// changes both.
open class CLGeocoder: NSObject {
    private var request: (any GeocodeRequest)?
    private var completion: CLGeocodeCompletionHandler?
    private var generation = 0

    public override init() {
        super.init()
    }

    /// Whether a request is in progress.
    open var isGeocoding: Bool { completion != nil }

    open func reverseGeocodeLocation(_ location: CLLocation, completionHandler: @escaping CLGeocodeCompletionHandler) {
        reverseGeocodeLocation(location, preferredLocale: nil, completionHandler: completionHandler)
    }

    /// `locale` picks the language of the names; nil for the device's.
    open func reverseGeocodeLocation(_ location: CLLocation, preferredLocale locale: Locale?,
                                     completionHandler: @escaping CLGeocodeCompletionHandler) {
        let coordinate = location.coordinate
        start(completionHandler) { service, done in
            service.reverseGeocode(latitude: coordinate.latitude, longitude: coordinate.longitude,
                                   localeIdentifier: locale?.identifier, completion: done)
        }
    }

    open func geocodeAddressString(_ addressString: String, completionHandler: @escaping CLGeocodeCompletionHandler) {
        geocodeAddressString(addressString, in: nil, preferredLocale: nil, completionHandler: completionHandler)
    }

    /// Prefers results inside `region` when it's a `CLCircularRegion`.
    open func geocodeAddressString(_ addressString: String, in region: CLRegion?,
                                   completionHandler: @escaping CLGeocodeCompletionHandler) {
        geocodeAddressString(addressString, in: region, preferredLocale: nil, completionHandler: completionHandler)
    }

    open func geocodeAddressString(_ addressString: String, in region: CLRegion?, preferredLocale locale: Locale?,
                                   completionHandler: @escaping CLGeocodeCompletionHandler) {
        let bounds = (region as? CLCircularRegion).map(Self.bounds)
        start(completionHandler) { service, done in
            service.geocode(address: addressString, within: bounds, localeIdentifier: locale?.identifier, completion: done)
        }
    }

    /// Looks up an address dictionary (the old Address Book keys, as `addressDictionary` has them) as one line of
    /// text: its `FormattedAddressLines`, or else its street, city, state, ZIP and country.
    @available(*, deprecated, message: "Use geocodePostalAddress(_:completionHandler:)")
    open func geocodeAddressDictionary(_ addressDictionary: [AnyHashable: Any],
                                       completionHandler: @escaping @Sendable ([CLPlacemark]?, (any Error)?) -> Void) {
        geocodeAddressString(CLPlacemark._addressString(from: addressDictionary), in: nil, preferredLocale: nil,
                             completionHandler: completionHandler)
    }

    open func geocodePostalAddress(_ postalAddress: CNPostalAddress, completionHandler: @escaping CLGeocodeCompletionHandler) {
        geocodePostalAddress(postalAddress, preferredLocale: nil, completionHandler: completionHandler)
    }

    /// Looks the address up as one line of text (its parts, from the street to the country, separated by commas),
    /// as Android's geocoder takes no structured address.
    open func geocodePostalAddress(_ postalAddress: CNPostalAddress, preferredLocale locale: Locale?,
                                   completionHandler: @escaping CLGeocodeCompletionHandler) {
        let text = CNPostalAddressFormatter.string(from: postalAddress, style: .mailingAddress)
            .split(separator: "\n").joined(separator: ", ")
        guard !text.allSatisfy(\.isWhitespace) else {
            // An empty address finds nothing, without asking the platform's geocoder.
            start(completionHandler) { _, done in
                done(.success([]))
                return nil
            }
            return
        }
        geocodeAddressString(text, in: nil, preferredLocale: locale, completionHandler: completionHandler)
    }

    /// Cancels the request in progress; its completion gets `CLError.geocodeCanceled`.
    open func cancelGeocode() {
        guard let completion else { return }
        generation += 1
        request?.cancel()
        request = nil
        self.completion = nil
        DispatchQueue.main.async { completion(nil, CLError(.geocodeCanceled)) }
    }

    private func start(_ completionHandler: @escaping CLGeocodeCompletionHandler,
                       _ begin: @escaping (any GeocoderService, @escaping (Result<[GeocodedAddress], LocationFailure>) -> Void) -> (any GeocodeRequest)?) {
        // The geocoder's state lives on the main thread, where its completions run.
        guard MainThread.isCurrent else {
            DispatchQueue.main.async { self.start(completionHandler, begin) }
            return
        }
        cancelGeocode()
        guard let service = LocationServicesOverride.currentGeocoder, service.isAvailable else {
            DispatchQueue.main.async { completionHandler(nil, CLError(.network)) }
            return
        }
        generation += 1
        let generation = generation
        completion = completionHandler
        let started = begin(service) { [weak self] result in
            guard let self, generation == self.generation, let completion = self.completion else { return }
            self.completion = nil
            self.request = nil
            switch result {
            case .success(let addresses) where !addresses.isEmpty:
                completion(addresses.map(CLPlacemark.init(address:)), nil)
            case .success:
                completion(nil, CLError(.geocodeFoundNoResult))
            case .failure(let failure):
                completion(nil, CLLocationManager.error(failure))
            }
        }
        guard generation == self.generation, completion != nil else { return }
        if let started {
            request = started
        } else {
            completion = nil
            DispatchQueue.main.async { completionHandler(nil, CLError(.network)) }
        }
    }

    /// The latitude and longitude box around a circle.
    static func bounds(_ region: CLCircularRegion) -> GeoBounds {
        let latitudeDelta = region.radius / 111_320
        let longitudeDelta = region.radius / max(1, 111_320 * cos(region.center.latitude * .pi / 180))
        return GeoBounds(south: max(-90, region.center.latitude - latitudeDelta), west: max(-180, region.center.longitude - longitudeDelta),
                         north: min(90, region.center.latitude + latitudeDelta), east: min(180, region.center.longitude + longitudeDelta))
    }
}

extension CLGeocoder {
    public func reverseGeocodeLocation(_ location: CLLocation) async throws -> [CLPlacemark] {
        try await placemarks { reverseGeocodeLocation(location, completionHandler: $0) }
    }

    public func reverseGeocodeLocation(_ location: CLLocation, preferredLocale locale: Locale?) async throws -> [CLPlacemark] {
        try await placemarks { reverseGeocodeLocation(location, preferredLocale: locale, completionHandler: $0) }
    }

    public func geocodeAddressString(_ addressString: String) async throws -> [CLPlacemark] {
        try await placemarks { geocodeAddressString(addressString, completionHandler: $0) }
    }

    public func geocodeAddressString(_ addressString: String, in region: CLRegion?) async throws -> [CLPlacemark] {
        try await placemarks { geocodeAddressString(addressString, in: region, completionHandler: $0) }
    }

    public func geocodeAddressString(_ addressString: String, in region: CLRegion?, preferredLocale locale: Locale?) async throws -> [CLPlacemark] {
        try await placemarks { geocodeAddressString(addressString, in: region, preferredLocale: locale, completionHandler: $0) }
    }

    public func geocodePostalAddress(_ postalAddress: CNPostalAddress) async throws -> [CLPlacemark] {
        try await placemarks { geocodePostalAddress(postalAddress, completionHandler: $0) }
    }

    public func geocodePostalAddress(_ postalAddress: CNPostalAddress, preferredLocale locale: Locale?) async throws -> [CLPlacemark] {
        try await placemarks { geocodePostalAddress(postalAddress, preferredLocale: locale, completionHandler: $0) }
    }

    private func placemarks(_ start: (@escaping CLGeocodeCompletionHandler) -> Void) async throws -> [CLPlacemark] {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<[CLPlacemark], any Error>) in
            start { placemarks, error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume(returning: placemarks ?? []) }
            }
        }
    }
}

/// Whether the caller is on the main thread or in a block of the main queue (which, after `dispatch_main` on Linux,
/// runs on another thread).
enum MainThread {
    private static let key: DispatchSpecificKey<Bool> = {
        let key = DispatchSpecificKey<Bool>()
        DispatchQueue.main.setSpecific(key: key, value: true)
        return key
    }()

    static var isCurrent: Bool { Thread.isMainThread || DispatchQueue.getSpecific(key: key) == true }
}
