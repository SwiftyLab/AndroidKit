// How system value types show themselves (a placemark, a duration), people as transferable values, and the parts of
// a union value parameter that a parameter summary can name.

import CoreLocation
import SwiftUI

extension CLPlacemark {
    /// The place's name (or its street, then its town), with its town, region and country below.
    public var displayRepresentation: DisplayRepresentation {
        let title = name ?? thoroughfare ?? locality ?? country ?? ""
        let subtitle = [locality, administrativeArea, country].compactMap { $0 }.filter { $0 != title }
            .joined(separator: ", ")
        return DisplayRepresentation(
            title: LocalizedStringResource(String.LocalizationValue(title)),
            subtitle: subtitle.isEmpty ? nil : LocalizedStringResource(String.LocalizationValue(subtitle))
        )
    }

    public static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(name: "Location")
    }
}

extension Swift.Duration {
    /// The duration in hours, minutes and seconds, in words ("1 hour, 5 minutes").
    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: LocalizedStringResource(String.LocalizationValue(
            formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide))
        )))
    }

    public static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(name: "Duration")
    }
}

extension IntentPerson: Transferable {
    /// How a person transfers: as itself, to intents that take people.
    public typealias Representation = IntentValueRepresentation<IntentPerson, IntentPerson>

    /// A person transfers as itself, to intents that take people.
    public static var transferRepresentation: Representation {
        IntentValueRepresentation<IntentPerson, IntentPerson>(exporting: { $0 }, importing: { $0 })
    }
}

extension IntentParameter where Value.ValueType: AppUnionValue {
    /// The parameter's case, for a parameter summary that names it.
    public final var type: IntentParameter<Value>.AppUnionValueComponent { .type }

    /// The parameter's case's value, for a parameter summary that names it.
    public final var value: IntentParameter<Value>.AppUnionValueComponent { .value }
}
