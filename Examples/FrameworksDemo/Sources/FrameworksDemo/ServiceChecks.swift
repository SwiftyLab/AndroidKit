import CoreLocation
import UIKit
import UserNotifications

/// Asks for when-in-use authorization, then one location, then that location's address.
final class LocationCheck: NSObject, CLLocationManagerDelegate {
    static let shared = LocationCheck()
    private let manager = CLLocationManager()
    private let geocoder = CLGeocoder()
    private var waiting = false

    func run() {
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        waiting = true
        let status = manager.authorizationStatus
        Smoke.log("location", .info, "status \(status.rawValue), services enabled \(CLLocationManager.locationServicesEnabled())")
        if status == .notDetermined {
            manager.requestWhenInUseAuthorization()
        } else {
            locateIfAuthorized()
        }
    }

    private func locateIfAuthorized() {
        guard waiting else { return }
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            Smoke.log("location", .info, "authorized (accuracy \(manager.accuracyAuthorization.rawValue)); requesting a location")
            manager.requestLocation()
        case .notDetermined:
            break
        default:
            waiting = false
            Smoke.log("location", .fail, "not authorized: \(manager.authorizationStatus.rawValue)")
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Smoke.log("location", .info, "authorization changed to \(manager.authorizationStatus.rawValue)")
        locateIfAuthorized()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard waiting, let location = locations.last else { return }
        waiting = false
        let c = location.coordinate
        Smoke.log("location", .info, String(format: "location %.5f, %.5f ±%.0f m", c.latitude, c.longitude, location.horizontalAccuracy))
        geocoder.reverseGeocodeLocation(location) { placemarks, error in
            if let placemark = placemarks?.first {
                let parts = [placemark.name, placemark.locality, placemark.subAdministrativeArea, placemark.administrativeArea,
                             placemark.isoCountryCode]
                Smoke.log("location", .pass, String(format: "%.4f, %.4f is ", c.latitude, c.longitude) + parts.compactMap { $0 }.joined(separator: ", "))
            } else {
                Smoke.log("location", .fail, "located, but reverse geocoding failed: \(String(describing: error))")
            }
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        waiting = false
        Smoke.log("location", .fail, "didFailWithError \(error)")
    }
}

/// Asks to post notifications, then schedules one five seconds out with an action button.
final class NotificationsCheck: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationsCheck()
    static let category = "FrameworksDemo.smoke"
    static let action = "FrameworksDemo.acknowledge"

    func run() {
        let center = UNUserNotificationCenter.current()
        let action = UNNotificationAction(identifier: Self.action, title: "Acknowledge", options: [])
        center.setNotificationCategories([
            UNNotificationCategory(identifier: Self.category, actions: [action], intentIdentifiers: [], options: [.customDismissAction]),
        ])
        center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
            Smoke.log("notifications", granted ? .info : .fail, "authorization granted \(granted), error \(String(describing: error))")
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = "Smoke test"
            content.body = "Scheduled five seconds ago. Try the action button."
            content.categoryIdentifier = Self.category
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)
            let request = UNNotificationRequest(identifier: "smoke-\(Int(Date().timeIntervalSince1970))", content: content, trigger: trigger)
            center.add(request) { error in
                if let error {
                    Smoke.log("notifications", .fail, "add failed: \(error)")
                } else {
                    center.getPendingNotificationRequests { pending in
                        Smoke.log("notifications", .info, "scheduled \(request.identifier); \(pending.count) pending")
                    }
                }
            }
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        Smoke.log("notifications", .pass, "willPresent \(notification.request.identifier) while in front")
        completionHandler([.banner, .list, .sound])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        Smoke.log("notifications", .pass, "didReceive \(response.actionIdentifier) for \(response.notification.request.identifier)")
        completionHandler()
    }
}
