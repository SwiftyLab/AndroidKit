// The options iOS's `@Parameter` initializers take for each kind of value (a range and control style for
// numbers, a unit for measurements, a kind for dates, a mode for people, an options provider, resolvers, …),
// the units and styles they name, and the typed properties that read the options back. The options are kept
// as declared and read by the prompts and resolvers that run on Android. There's one initializer for each of
// iOS's, so the file is long and regular.

import CoreLocation
import UniformTypeIdentifiers

extension IntentParameter {
    /// The bounds a number parameter's values stay within.
    public typealias InclusiveRange<Bound: Comparable> = (lowerBound: Bound, upperBound: Bound)
}

extension IntentParameter where Value.ValueType == Measurement<UnitAcceleration> {
    public enum Acceleration: Hashable, CaseIterable, Sendable {
        case gravity
        case metersPerSecondSquared

        /// The Foundation unit of the case.
        var _dimension: UnitAcceleration {
            switch self {
            case .gravity: return .gravity
            case .metersPerSecondSquared: return .metersPerSecondSquared
            }
        }
    }

    public final var defaultUnit: IntentParameter<Value>.Acceleration? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public final var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public final var unit: IntentParameter<Value>.Acceleration? { _options.value(for: "unit") }

    public final var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameter where Value.ValueType == Measurement<UnitAngle> {
    public enum Angle: Hashable, CaseIterable, Sendable {
        case arcMinutes
        case arcSeconds
        case degrees
        case gradians
        case radians
        case revolutions

        /// The Foundation unit of the case.
        var _dimension: UnitAngle {
            switch self {
            case .arcMinutes: return .arcMinutes
            case .arcSeconds: return .arcSeconds
            case .degrees: return .degrees
            case .gradians: return .gradians
            case .radians: return .radians
            case .revolutions: return .revolutions
            }
        }
    }

    public final var defaultUnit: IntentParameter<Value>.Angle? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public final var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public final var unit: IntentParameter<Value>.Angle? { _options.value(for: "unit") }

    public final var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameter where Value.ValueType == Measurement<UnitArea> {
    public enum Area: Hashable, CaseIterable, Sendable {
        case acres
        case ares
        case hectares
        case squareCentimeters
        case squareFeet
        case squareInches
        case squareKilometers
        case squareMegameters
        case squareMeters
        case squareMicrometers
        case squareMiles
        case squareMillimeters
        case squareNanometers
        case squareYards

        /// The Foundation unit of the case.
        var _dimension: UnitArea {
            switch self {
            case .acres: return .acres
            case .ares: return .ares
            case .hectares: return .hectares
            case .squareCentimeters: return .squareCentimeters
            case .squareFeet: return .squareFeet
            case .squareInches: return .squareInches
            case .squareKilometers: return .squareKilometers
            case .squareMegameters: return .squareMegameters
            case .squareMeters: return .squareMeters
            case .squareMicrometers: return .squareMicrometers
            case .squareMiles: return .squareMiles
            case .squareMillimeters: return .squareMillimeters
            case .squareNanometers: return .squareNanometers
            case .squareYards: return .squareYards
            }
        }
    }

    public final var defaultUnit: IntentParameter<Value>.Area? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public final var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public final var unit: IntentParameter<Value>.Area? { _options.value(for: "unit") }

    public final var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameter where Value.ValueType == Measurement<UnitConcentrationMass> {
    public enum ConcentrationMass: Hashable, CaseIterable, Sendable {
        case gramsPerLiter
        case milligramsPerDeciliter

        /// The Foundation unit of the case.
        var _dimension: UnitConcentrationMass {
            switch self {
            case .gramsPerLiter: return .gramsPerLiter
            case .milligramsPerDeciliter: return .milligramsPerDeciliter
            }
        }
    }

    public final var defaultUnit: IntentParameter<Value>.ConcentrationMass? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public final var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public final var unit: IntentParameter<Value>.ConcentrationMass? { _options.value(for: "unit") }

    public final var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameter {
    public enum DateKind: Hashable, Sendable {
        case date
        case time
        case dateTime
    }

    public enum DoubleControlStyle: Hashable, Sendable {
        case stepper
        case field
        case slider
    }

    public enum IntControlStyle: Hashable, Sendable {
        case stepper
        case field
    }

    public enum PlacemarkDisplayStyle: Hashable, Sendable {
        case name
        case address
        case city
    }
}

extension IntentParameter where Value.ValueType == Measurement<UnitDispersion> {
    public enum Dispersion: Hashable, CaseIterable, Sendable {
        case partsPerMillion

        /// The Foundation unit of the case.
        var _dimension: UnitDispersion {
            switch self {
            case .partsPerMillion: return .partsPerMillion
            }
        }
    }

    public final var defaultUnit: IntentParameter<Value>.Dispersion? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public final var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public final var unit: IntentParameter<Value>.Dispersion? { _options.value(for: "unit") }

    public final var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameter where Value.ValueType == Measurement<UnitDuration> {
    public enum Duration: Hashable, CaseIterable, Sendable {
        case hours
        case microseconds
        case milliseconds
        case minutes
        case nanoseconds
        case picoseconds
        case seconds

        /// The Foundation unit of the case.
        var _dimension: UnitDuration {
            switch self {
            case .hours: return .hours
            case .microseconds: return .microseconds
            case .milliseconds: return .milliseconds
            case .minutes: return .minutes
            case .nanoseconds: return .nanoseconds
            case .picoseconds: return .picoseconds
            case .seconds: return .seconds
            }
        }
    }

    public final var defaultUnit: IntentParameter<Value>.Duration? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public final var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public final var unit: IntentParameter<Value>.Duration? { _options.value(for: "unit") }

    public final var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameter where Value.ValueType == Swift.Duration {
    public enum DurationUnit: String, Hashable, CaseIterable, Sendable {
        case hours
        case microseconds
        case milliseconds
        case minutes
        case nanoseconds
        case picoseconds
        case seconds
    }

    public final var defaultUnit: IntentParameter<Value>.DurationUnit? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public final var unit: IntentParameter<Value>.DurationUnit? { _options.value(for: "unit") }
}

extension IntentParameter where Value.ValueType == Measurement<UnitElectricCharge> {
    public enum ElectricCharge: Hashable, CaseIterable, Sendable {
        case ampereHours
        case coulombs
        case kiloampereHours
        case megaampereHours
        case microampereHours
        case milliampereHours

        /// The Foundation unit of the case.
        var _dimension: UnitElectricCharge {
            switch self {
            case .ampereHours: return .ampereHours
            case .coulombs: return .coulombs
            case .kiloampereHours: return .kiloampereHours
            case .megaampereHours: return .megaampereHours
            case .microampereHours: return .microampereHours
            case .milliampereHours: return .milliampereHours
            }
        }
    }

    public final var defaultUnit: IntentParameter<Value>.ElectricCharge? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public final var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public final var unit: IntentParameter<Value>.ElectricCharge? { _options.value(for: "unit") }

    public final var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameter where Value.ValueType == Measurement<UnitElectricCurrent> {
    public enum ElectricCurrent: Hashable, CaseIterable, Sendable {
        case amperes
        case kiloamperes
        case megaamperes
        case microamperes
        case milliamperes

        /// The Foundation unit of the case.
        var _dimension: UnitElectricCurrent {
            switch self {
            case .amperes: return .amperes
            case .kiloamperes: return .kiloamperes
            case .megaamperes: return .megaamperes
            case .microamperes: return .microamperes
            case .milliamperes: return .milliamperes
            }
        }
    }

    public final var defaultUnit: IntentParameter<Value>.ElectricCurrent? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public final var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public final var unit: IntentParameter<Value>.ElectricCurrent? { _options.value(for: "unit") }

    public final var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameter where Value.ValueType == Measurement<UnitElectricPotentialDifference> {
    public enum ElectricPotentialDifference: Hashable, CaseIterable, Sendable {
        case kilovolts
        case megavolts
        case microvolts
        case millivolts
        case volts

        /// The Foundation unit of the case.
        var _dimension: UnitElectricPotentialDifference {
            switch self {
            case .kilovolts: return .kilovolts
            case .megavolts: return .megavolts
            case .microvolts: return .microvolts
            case .millivolts: return .millivolts
            case .volts: return .volts
            }
        }
    }

    public final var defaultUnit: IntentParameter<Value>.ElectricPotentialDifference? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public final var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public final var unit: IntentParameter<Value>.ElectricPotentialDifference? { _options.value(for: "unit") }

    public final var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameter where Value.ValueType == Measurement<UnitElectricResistance> {
    public enum ElectricResistance: Hashable, CaseIterable, Sendable {
        case kiloohms
        case megaohms
        case microohms
        case milliohms
        case ohms

        /// The Foundation unit of the case.
        var _dimension: UnitElectricResistance {
            switch self {
            case .kiloohms: return .kiloohms
            case .megaohms: return .megaohms
            case .microohms: return .microohms
            case .milliohms: return .milliohms
            case .ohms: return .ohms
            }
        }
    }

    public final var defaultUnit: IntentParameter<Value>.ElectricResistance? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public final var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public final var unit: IntentParameter<Value>.ElectricResistance? { _options.value(for: "unit") }

    public final var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameter where Value.ValueType == Measurement<UnitEnergy> {
    public enum Energy: Hashable, CaseIterable, Sendable {
        case calories
        case joules
        case kilocalories
        case kilojoules
        case kilowattHours

        /// The Foundation unit of the case.
        var _dimension: UnitEnergy {
            switch self {
            case .calories: return .calories
            case .joules: return .joules
            case .kilocalories: return .kilocalories
            case .kilojoules: return .kilojoules
            case .kilowattHours: return .kilowattHours
            }
        }
    }

    public final var defaultUnit: IntentParameter<Value>.Energy? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public final var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public final var unit: IntentParameter<Value>.Energy? { _options.value(for: "unit") }

    public final var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameter where Value.ValueType == Measurement<UnitFrequency> {
    public enum Frequency: Hashable, CaseIterable, Sendable {
        case framesPerSecond
        case gigahertz
        case hertz
        case kilohertz
        case megahertz
        case microhertz
        case millihertz
        case nanohertz
        case terahertz

        /// The Foundation unit of the case.
        var _dimension: UnitFrequency {
            switch self {
            case .framesPerSecond: return .framesPerSecond
            case .gigahertz: return .gigahertz
            case .hertz: return .hertz
            case .kilohertz: return .kilohertz
            case .megahertz: return .megahertz
            case .microhertz: return .microhertz
            case .millihertz: return .millihertz
            case .nanohertz: return .nanohertz
            case .terahertz: return .terahertz
            }
        }
    }

    public final var defaultUnit: IntentParameter<Value>.Frequency? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public final var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public final var unit: IntentParameter<Value>.Frequency? { _options.value(for: "unit") }

    public final var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameter where Value.ValueType == Measurement<UnitFuelEfficiency> {
    public enum FuelEfficiency: Hashable, CaseIterable, Sendable {
        case litersPer100Kilometers
        case milesPerGallon
        case milesPerImperialGallon

        /// The Foundation unit of the case.
        var _dimension: UnitFuelEfficiency {
            switch self {
            case .litersPer100Kilometers: return .litersPer100Kilometers
            case .milesPerGallon: return .milesPerGallon
            case .milesPerImperialGallon: return .milesPerImperialGallon
            }
        }
    }

    public final var defaultUnit: IntentParameter<Value>.FuelEfficiency? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public final var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public final var unit: IntentParameter<Value>.FuelEfficiency? { _options.value(for: "unit") }

    public final var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameter where Value.ValueType == Measurement<UnitIlluminance> {
    public enum Illuminance: Hashable, CaseIterable, Sendable {
        case lux

        /// The Foundation unit of the case.
        var _dimension: UnitIlluminance {
            switch self {
            case .lux: return .lux
            }
        }
    }

    public final var defaultUnit: IntentParameter<Value>.Illuminance? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public final var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public final var unit: IntentParameter<Value>.Illuminance? { _options.value(for: "unit") }

    public final var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameter where Value.ValueType == Measurement<UnitInformationStorage> {
    public enum InformationStorage: Hashable, CaseIterable, Sendable {
        case bits
        case bytes
        case exabits
        case exabytes
        case exbibits
        case exbibytes
        case gibibits
        case gibibytes
        case gigabits
        case gigabytes
        case kibibits
        case kibibytes
        case kilobits
        case kilobytes
        case mebibits
        case mebibytes
        case megabits
        case megabytes
        case nibbles
        case pebibits
        case pebibytes
        case petabits
        case petabytes
        case tebibits
        case tebibytes
        case terabits
        case terabytes
        case yobibits
        case yobibytes
        case yottabits
        case yottabytes
        case zebibits
        case zebibytes
        case zettabits
        case zettabytes

        /// The Foundation unit of the case.
        var _dimension: UnitInformationStorage {
            switch self {
            case .bits: return .bits
            case .bytes: return .bytes
            case .exabits: return .exabits
            case .exabytes: return .exabytes
            case .exbibits: return .exbibits
            case .exbibytes: return .exbibytes
            case .gibibits: return .gibibits
            case .gibibytes: return .gibibytes
            case .gigabits: return .gigabits
            case .gigabytes: return .gigabytes
            case .kibibits: return .kibibits
            case .kibibytes: return .kibibytes
            case .kilobits: return .kilobits
            case .kilobytes: return .kilobytes
            case .mebibits: return .mebibits
            case .mebibytes: return .mebibytes
            case .megabits: return .megabits
            case .megabytes: return .megabytes
            case .nibbles: return .nibbles
            case .pebibits: return .pebibits
            case .pebibytes: return .pebibytes
            case .petabits: return .petabits
            case .petabytes: return .petabytes
            case .tebibits: return .tebibits
            case .tebibytes: return .tebibytes
            case .terabits: return .terabits
            case .terabytes: return .terabytes
            case .yobibits: return .yobibits
            case .yobibytes: return .yobibytes
            case .yottabits: return .yottabits
            case .yottabytes: return .yottabytes
            case .zebibits: return .zebibits
            case .zebibytes: return .zebibytes
            case .zettabits: return .zettabits
            case .zettabytes: return .zettabytes
            }
        }
    }

    public final var defaultUnit: IntentParameter<Value>.InformationStorage? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public final var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public final var unit: IntentParameter<Value>.InformationStorage? { _options.value(for: "unit") }

    public final var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameter where Value.ValueType == Measurement<UnitLength> {
    public enum Length: Hashable, CaseIterable, Sendable {
        case astronomicalUnits
        case centimeters
        case decameters
        case decimeters
        case fathoms
        case feet
        case furlongs
        case hectometers
        case inches
        case kilometers
        case lightyears
        case megameters
        case meters
        case micrometers
        case miles
        case millimeters
        case nanometers
        case nauticalMiles
        case parsecs
        case picometers
        case scandinavianMiles
        case yards

        /// The Foundation unit of the case.
        var _dimension: UnitLength {
            switch self {
            case .astronomicalUnits: return .astronomicalUnits
            case .centimeters: return .centimeters
            case .decameters: return .decameters
            case .decimeters: return .decimeters
            case .fathoms: return .fathoms
            case .feet: return .feet
            case .furlongs: return .furlongs
            case .hectometers: return .hectometers
            case .inches: return .inches
            case .kilometers: return .kilometers
            case .lightyears: return .lightyears
            case .megameters: return .megameters
            case .meters: return .meters
            case .micrometers: return .micrometers
            case .miles: return .miles
            case .millimeters: return .millimeters
            case .nanometers: return .nanometers
            case .nauticalMiles: return .nauticalMiles
            case .parsecs: return .parsecs
            case .picometers: return .picometers
            case .scandinavianMiles: return .scandinavianMiles
            case .yards: return .yards
            }
        }
    }

    public final var defaultUnit: IntentParameter<Value>.Length? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public final var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public final var unit: IntentParameter<Value>.Length? { _options.value(for: "unit") }

    public final var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameter where Value.ValueType == Measurement<UnitMass> {
    public enum Mass: Hashable, CaseIterable, Sendable {
        case carats
        case centigrams
        case decigrams
        case grams
        case kilograms
        case metricTons
        case micrograms
        case milligrams
        case nanograms
        case ounces
        case ouncesTroy
        case picograms
        case pounds
        case shortTons
        case slugs
        case stones

        /// The Foundation unit of the case.
        var _dimension: UnitMass {
            switch self {
            case .carats: return .carats
            case .centigrams: return .centigrams
            case .decigrams: return .decigrams
            case .grams: return .grams
            case .kilograms: return .kilograms
            case .metricTons: return .metricTons
            case .micrograms: return .micrograms
            case .milligrams: return .milligrams
            case .nanograms: return .nanograms
            case .ounces: return .ounces
            case .ouncesTroy: return .ouncesTroy
            case .picograms: return .picograms
            case .pounds: return .pounds
            case .shortTons: return .shortTons
            case .slugs: return .slugs
            case .stones: return .stones
            }
        }
    }

    public final var defaultUnit: IntentParameter<Value>.Mass? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public final var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public final var unit: IntentParameter<Value>.Mass? { _options.value(for: "unit") }

    public final var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameter where Value.ValueType == Measurement<UnitPower> {
    public enum Power: Hashable, CaseIterable, Sendable {
        case femtowatts
        case gigawatts
        case horsepower
        case kilowatts
        case megawatts
        case microwatts
        case milliwatts
        case nanowatts
        case picowatts
        case terawatts
        case watts

        /// The Foundation unit of the case.
        var _dimension: UnitPower {
            switch self {
            case .femtowatts: return .femtowatts
            case .gigawatts: return .gigawatts
            case .horsepower: return .horsepower
            case .kilowatts: return .kilowatts
            case .megawatts: return .megawatts
            case .microwatts: return .microwatts
            case .milliwatts: return .milliwatts
            case .nanowatts: return .nanowatts
            case .picowatts: return .picowatts
            case .terawatts: return .terawatts
            case .watts: return .watts
            }
        }
    }

    public final var defaultUnit: IntentParameter<Value>.Power? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public final var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public final var unit: IntentParameter<Value>.Power? { _options.value(for: "unit") }

    public final var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameter where Value.ValueType == Measurement<UnitPressure> {
    public enum Pressure: Hashable, CaseIterable, Sendable {
        case bars
        case gigapascals
        case hectopascals
        case inchesOfMercury
        case kilopascals
        case megapascals
        case millibars
        case millimetersOfMercury
        case newtonsPerMetersSquared
        case poundsForcePerSquareInch

        /// The Foundation unit of the case.
        var _dimension: UnitPressure {
            switch self {
            case .bars: return .bars
            case .gigapascals: return .gigapascals
            case .hectopascals: return .hectopascals
            case .inchesOfMercury: return .inchesOfMercury
            case .kilopascals: return .kilopascals
            case .megapascals: return .megapascals
            case .millibars: return .millibars
            case .millimetersOfMercury: return .millimetersOfMercury
            case .newtonsPerMetersSquared: return .newtonsPerMetersSquared
            case .poundsForcePerSquareInch: return .poundsForcePerSquareInch
            }
        }
    }

    public final var defaultUnit: IntentParameter<Value>.Pressure? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public final var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public final var unit: IntentParameter<Value>.Pressure? { _options.value(for: "unit") }

    public final var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameter where Value.ValueType == Measurement<UnitSpeed> {
    public enum Speed: Hashable, CaseIterable, Sendable {
        case kilometersPerHour
        case knots
        case metersPerSecond
        case milesPerHour

        /// The Foundation unit of the case.
        var _dimension: UnitSpeed {
            switch self {
            case .kilometersPerHour: return .kilometersPerHour
            case .knots: return .knots
            case .metersPerSecond: return .metersPerSecond
            case .milesPerHour: return .milesPerHour
            }
        }
    }

    public final var defaultUnit: IntentParameter<Value>.Speed? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public final var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public final var unit: IntentParameter<Value>.Speed? { _options.value(for: "unit") }

    public final var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameter where Value.ValueType == Measurement<UnitTemperature> {
    public enum Temperature: Hashable, CaseIterable, Sendable {
        case celsius
        case fahrenheit
        case kelvin

        /// The Foundation unit of the case.
        var _dimension: UnitTemperature {
            switch self {
            case .celsius: return .celsius
            case .fahrenheit: return .fahrenheit
            case .kelvin: return .kelvin
            }
        }
    }

    public final var defaultUnit: IntentParameter<Value>.Temperature? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public final var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public final var unit: IntentParameter<Value>.Temperature? { _options.value(for: "unit") }

    public final var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameter where Value.ValueType == Measurement<UnitVolume> {
    public enum Volume: Hashable, CaseIterable, Sendable {
        case acreFeet
        case bushels
        case centiliters
        case cubicCentimeters
        case cubicDecimeters
        case cubicFeet
        case cubicInches
        case cubicKilometers
        case cubicMeters
        case cubicMiles
        case cubicMillimeters
        case cubicYards
        case cups
        case deciliters
        case fluidOunces
        case gallons
        case imperialFluidOunces
        case imperialGallons
        case imperialPints
        case imperialQuarts
        case imperialTablespoons
        case imperialTeaspoons
        case kiloliters
        case liters
        case megaliters
        case metricCups
        case milliliters
        case pints
        case quarts
        case tablespoons
        case teaspoons

        /// The Foundation unit of the case.
        var _dimension: UnitVolume {
            switch self {
            case .acreFeet: return .acreFeet
            case .bushels: return .bushels
            case .centiliters: return .centiliters
            case .cubicCentimeters: return .cubicCentimeters
            case .cubicDecimeters: return .cubicDecimeters
            case .cubicFeet: return .cubicFeet
            case .cubicInches: return .cubicInches
            case .cubicKilometers: return .cubicKilometers
            case .cubicMeters: return .cubicMeters
            case .cubicMiles: return .cubicMiles
            case .cubicMillimeters: return .cubicMillimeters
            case .cubicYards: return .cubicYards
            case .cups: return .cups
            case .deciliters: return .deciliters
            case .fluidOunces: return .fluidOunces
            case .gallons: return .gallons
            case .imperialFluidOunces: return .imperialFluidOunces
            case .imperialGallons: return .imperialGallons
            case .imperialPints: return .imperialPints
            case .imperialQuarts: return .imperialQuarts
            case .imperialTablespoons: return .imperialTablespoons
            case .imperialTeaspoons: return .imperialTeaspoons
            case .kiloliters: return .kiloliters
            case .liters: return .liters
            case .megaliters: return .megaliters
            case .metricCups: return .metricCups
            case .milliliters: return .milliliters
            case .pints: return .pints
            case .quarts: return .quarts
            case .tablespoons: return .tablespoons
            case .teaspoons: return .teaspoons
            }
        }
    }

    public final var defaultUnit: IntentParameter<Value>.Volume? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public final var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public final var unit: IntentParameter<Value>.Volume? { _options.value(for: "unit") }

    public final var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameter where Value.ValueType == Double {
    public final var controlStyle: IntentParameter<Value>.DoubleControlStyle? { _options.value(for: "controlStyle") }
}

extension IntentParameter where Value.ValueType == Int {
    public final var controlStyle: IntentParameter<Value>.IntControlStyle? { _options.value(for: "controlStyle") }
}

extension IntentParameter where Value.ValueType == IntentCurrencyAmount {
    public final var currencyCodes: [String]? { _options.value(for: "currencyCodes") }

    public final var inclusiveRange: IntentParameter<Value>.InclusiveRange<Decimal>? { _options.value(for: "inclusiveRange") }
}

extension IntentParameter where Value.ValueType == Date {
    public final var dateKind: IntentParameter<Value>.DateKind? { _options.value(for: "kind") }
}

extension IntentParameter where Value.ValueType == DateComponents {
    public final var dateKind: IntentParameter<Value>.DateKind? { _options.value(for: "kind") }
}

extension IntentParameter where Value.ValueType == Bool {
    public final var displayName: Bool.IntentDisplayName? { _options.value(for: "displayName") }
}

extension IntentParameter where Value.ValueType == CLPlacemark {
    public final var displayStyle: IntentParameter<Value>.PlacemarkDisplayStyle? { _options.value(for: "displayStyle") }
}

extension IntentParameter where Value.ValueType == String {
    public final var inputOptions: String.IntentInputOptions? { _options.value(for: "inputOptions") }
}

extension IntentParameter where Value.ValueType == IntentPerson {
    public final var parameterMode: IntentPerson.ParameterMode? { _options.value(for: "mode") }
}

extension IntentParameterContext where Value.ValueType == Double {
    public var controlStyle: IntentParameter<Value>.DoubleControlStyle? { _options.value(for: "controlStyle") }

    public var inclusiveRange: IntentParameter<Value>.InclusiveRange<Double>? { _options.value(for: "inclusiveRange") }
}

extension IntentParameterContext where Value.ValueType == Int {
    public var controlStyle: IntentParameter<Value>.IntControlStyle? { _options.value(for: "controlStyle") }

    public var inclusiveRange: IntentParameter<Value>.InclusiveRange<Int>? { _options.value(for: "inclusiveRange") }
}

extension IntentParameterContext where Value.ValueType == IntentCurrencyAmount {
    public var currencyCodes: [String]? { _options.value(for: "currencyCodes") }

    public var inclusiveRange: IntentParameter<Value>.InclusiveRange<Decimal>? { _options.value(for: "inclusiveRange") }
}

extension IntentParameterContext where Value.ValueType == Date {
    public var dateKind: IntentParameter<Value>.DateKind? { _options.value(for: "kind") }
}

extension IntentParameterContext where Value.ValueType == DateComponents {
    public var dateKind: IntentParameter<Value>.DateKind? { _options.value(for: "kind") }
}

extension IntentParameterContext where Value.ValueType == Swift.Duration {
    public var defaultUnit: IntentParameter<Swift.Duration>.DurationUnit? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public var unit: IntentParameter<Swift.Duration>.DurationUnit? { _options.value(for: "unit") }
}

extension IntentParameterContext where Value.ValueType == Measurement<UnitAcceleration> {
    public var defaultUnit: IntentParameter<Measurement<UnitAcceleration>>.Acceleration? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public var unit: IntentParameter<Measurement<UnitAcceleration>>.Acceleration? { _options.value(for: "unit") }

    public var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameterContext where Value.ValueType == Measurement<UnitAngle> {
    public var defaultUnit: IntentParameter<Measurement<UnitAngle>>.Angle? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public var unit: IntentParameter<Measurement<UnitAngle>>.Angle? { _options.value(for: "unit") }

    public var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameterContext where Value.ValueType == Measurement<UnitArea> {
    public var defaultUnit: IntentParameter<Measurement<UnitArea>>.Area? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public var unit: IntentParameter<Measurement<UnitArea>>.Area? { _options.value(for: "unit") }

    public var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameterContext where Value.ValueType == Measurement<UnitConcentrationMass> {
    public var defaultUnit: IntentParameter<Measurement<UnitConcentrationMass>>.ConcentrationMass? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public var unit: IntentParameter<Measurement<UnitConcentrationMass>>.ConcentrationMass? { _options.value(for: "unit") }

    public var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameterContext where Value.ValueType == Measurement<UnitDispersion> {
    public var defaultUnit: IntentParameter<Measurement<UnitDispersion>>.Dispersion? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public var unit: IntentParameter<Measurement<UnitDispersion>>.Dispersion? { _options.value(for: "unit") }

    public var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameterContext where Value.ValueType == Measurement<UnitDuration> {
    public var defaultUnit: IntentParameter<Measurement<UnitDuration>>.Duration? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public var unit: IntentParameter<Measurement<UnitDuration>>.Duration? { _options.value(for: "unit") }

    public var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameterContext where Value.ValueType == Measurement<UnitElectricCharge> {
    public var defaultUnit: IntentParameter<Measurement<UnitElectricCharge>>.ElectricCharge? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public var unit: IntentParameter<Measurement<UnitElectricCharge>>.ElectricCharge? { _options.value(for: "unit") }

    public var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameterContext where Value.ValueType == Measurement<UnitElectricCurrent> {
    public var defaultUnit: IntentParameter<Measurement<UnitElectricCurrent>>.ElectricCurrent? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public var unit: IntentParameter<Measurement<UnitElectricCurrent>>.ElectricCurrent? { _options.value(for: "unit") }

    public var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameterContext where Value.ValueType == Measurement<UnitElectricPotentialDifference> {
    public var defaultUnit: IntentParameter<Measurement<UnitElectricPotentialDifference>>.ElectricPotentialDifference? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public var unit: IntentParameter<Measurement<UnitElectricPotentialDifference>>.ElectricPotentialDifference? { _options.value(for: "unit") }

    public var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameterContext where Value.ValueType == Measurement<UnitElectricResistance> {
    public var defaultUnit: IntentParameter<Measurement<UnitElectricResistance>>.ElectricResistance? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public var unit: IntentParameter<Measurement<UnitElectricResistance>>.ElectricResistance? { _options.value(for: "unit") }

    public var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameterContext where Value.ValueType == Measurement<UnitEnergy> {
    public var defaultUnit: IntentParameter<Measurement<UnitEnergy>>.Energy? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public var unit: IntentParameter<Measurement<UnitEnergy>>.Energy? { _options.value(for: "unit") }

    public var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameterContext where Value.ValueType == Measurement<UnitFrequency> {
    public var defaultUnit: IntentParameter<Measurement<UnitFrequency>>.Frequency? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public var unit: IntentParameter<Measurement<UnitFrequency>>.Frequency? { _options.value(for: "unit") }

    public var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameterContext where Value.ValueType == Measurement<UnitFuelEfficiency> {
    public var defaultUnit: IntentParameter<Measurement<UnitFuelEfficiency>>.FuelEfficiency? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public var unit: IntentParameter<Measurement<UnitFuelEfficiency>>.FuelEfficiency? { _options.value(for: "unit") }

    public var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameterContext where Value.ValueType == Measurement<UnitIlluminance> {
    public var defaultUnit: IntentParameter<Measurement<UnitIlluminance>>.Illuminance? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public var unit: IntentParameter<Measurement<UnitIlluminance>>.Illuminance? { _options.value(for: "unit") }

    public var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameterContext where Value.ValueType == Measurement<UnitInformationStorage> {
    public var defaultUnit: IntentParameter<Measurement<UnitInformationStorage>>.InformationStorage? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public var unit: IntentParameter<Measurement<UnitInformationStorage>>.InformationStorage? { _options.value(for: "unit") }

    public var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameterContext where Value.ValueType == Measurement<UnitLength> {
    public var defaultUnit: IntentParameter<Measurement<UnitLength>>.Length? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public var unit: IntentParameter<Measurement<UnitLength>>.Length? { _options.value(for: "unit") }

    public var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameterContext where Value.ValueType == Measurement<UnitMass> {
    public var defaultUnit: IntentParameter<Measurement<UnitMass>>.Mass? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public var unit: IntentParameter<Measurement<UnitMass>>.Mass? { _options.value(for: "unit") }

    public var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameterContext where Value.ValueType == Measurement<UnitPower> {
    public var defaultUnit: IntentParameter<Measurement<UnitPower>>.Power? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public var unit: IntentParameter<Measurement<UnitPower>>.Power? { _options.value(for: "unit") }

    public var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameterContext where Value.ValueType == Measurement<UnitPressure> {
    public var defaultUnit: IntentParameter<Measurement<UnitPressure>>.Pressure? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public var unit: IntentParameter<Measurement<UnitPressure>>.Pressure? { _options.value(for: "unit") }

    public var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameterContext where Value.ValueType == Measurement<UnitSpeed> {
    public var defaultUnit: IntentParameter<Measurement<UnitSpeed>>.Speed? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public var unit: IntentParameter<Measurement<UnitSpeed>>.Speed? { _options.value(for: "unit") }

    public var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameterContext where Value.ValueType == Measurement<UnitTemperature> {
    public var defaultUnit: IntentParameter<Measurement<UnitTemperature>>.Temperature? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public var unit: IntentParameter<Measurement<UnitTemperature>>.Temperature? { _options.value(for: "unit") }

    public var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameterContext where Value.ValueType == Measurement<UnitVolume> {
    public var defaultUnit: IntentParameter<Measurement<UnitVolume>>.Volume? { _options.value(for: "defaultUnit") ?? _options.value(for: "unit") }

    public var supportsNegativeNumbers: Bool? { _options.value(for: "supportsNegativeNumbers") }

    public var unit: IntentParameter<Measurement<UnitVolume>>.Volume? { _options.value(for: "unit") }

    public var unitAdjustForLocale: Bool? { _options.value(for: "unitAdjustForLocale") ?? _options.value(for: "defaultUnitAdjustForLocale") }
}

extension IntentParameterContext where Value.ValueType == Bool {
    public var displayName: Bool.IntentDisplayName? { _options.value(for: "displayName") }
}

extension IntentParameterContext where Value.ValueType == CLPlacemark {
    public var displayStyle: IntentParameter<Value>.PlacemarkDisplayStyle? { _options.value(for: "displayStyle") }
}

extension IntentParameterContext where Value.ValueType == IntentPerson {
    public var parameterMode: IntentPerson.ParameterMode? { _options.value(for: "mode") }
}

extension IntentParameter where Value.ValueType == Double {
    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, controlStyle: IntentParameter<Value>.DoubleControlStyle = .stepper, inclusiveRange: IntentParameter<Value>.InclusiveRange<Value.ValueType>? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Double {
        var options: [String: Any] = [:]
        options["controlStyle"] = controlStyle
        options["inclusiveRange"] = inclusiveRange
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(description: LocalizedStringResource? = nil, controlStyle: IntentParameter<Value>.DoubleControlStyle = .stepper, inclusiveRange: IntentParameter<Value>.InclusiveRange<Value.ValueType>? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Double {
        var options: [String: Any] = [:]
        options["controlStyle"] = controlStyle
        options["inclusiveRange"] = inclusiveRange
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, controlStyle: IntentParameter<Value>.DoubleControlStyle = .stepper, inclusiveRange: IntentParameter<Value>.InclusiveRange<Value.ValueType>? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["controlStyle"] = controlStyle
        options["inclusiveRange"] = inclusiveRange
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, controlStyle: IntentParameter<Value>.DoubleControlStyle = .stepper, inclusiveRange: IntentParameter<Value>.InclusiveRange<Value.ValueType>? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["controlStyle"] = controlStyle
        options["inclusiveRange"] = inclusiveRange
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, controlStyle: IntentParameter<Value>.DoubleControlStyle = .stepper, inclusiveRange: IntentParameter<Value>.InclusiveRange<Value.ValueType>? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Double {
        var options: [String: Any] = [:]
        options["controlStyle"] = controlStyle
        options["inclusiveRange"] = inclusiveRange
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, controlStyle: IntentParameter<Value>.DoubleControlStyle = .stepper, inclusiveRange: IntentParameter<Value>.InclusiveRange<Value.ValueType>? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Double {
        var options: [String: Any] = [:]
        options["controlStyle"] = controlStyle
        options["inclusiveRange"] = inclusiveRange
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, controlStyle: IntentParameter<Value>.DoubleControlStyle = .stepper, inclusiveRange: IntentParameter<Value>.InclusiveRange<Value.ValueType>? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["controlStyle"] = controlStyle
        options["inclusiveRange"] = inclusiveRange
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, controlStyle: IntentParameter<Value>.DoubleControlStyle = .stepper, inclusiveRange: IntentParameter<Value>.InclusiveRange<Value.ValueType>? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["controlStyle"] = controlStyle
        options["inclusiveRange"] = inclusiveRange
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType == Int {
    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, controlStyle: IntentParameter<Value>.IntControlStyle = .stepper, inclusiveRange: IntentParameter<Value>.InclusiveRange<Value.ValueType>? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Int {
        var options: [String: Any] = [:]
        options["controlStyle"] = controlStyle
        options["inclusiveRange"] = inclusiveRange
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(description: LocalizedStringResource? = nil, controlStyle: IntentParameter<Value>.IntControlStyle = .stepper, inclusiveRange: IntentParameter<Value>.InclusiveRange<Value.ValueType>? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Int {
        var options: [String: Any] = [:]
        options["controlStyle"] = controlStyle
        options["inclusiveRange"] = inclusiveRange
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, controlStyle: IntentParameter<Value>.IntControlStyle = .stepper, inclusiveRange: IntentParameter<Value>.InclusiveRange<Value.ValueType>? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["controlStyle"] = controlStyle
        options["inclusiveRange"] = inclusiveRange
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, controlStyle: IntentParameter<Value>.IntControlStyle = .stepper, inclusiveRange: IntentParameter<Value>.InclusiveRange<Value.ValueType>? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["controlStyle"] = controlStyle
        options["inclusiveRange"] = inclusiveRange
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, controlStyle: IntentParameter<Value>.IntControlStyle = .stepper, inclusiveRange: IntentParameter<Value>.InclusiveRange<Value.ValueType>? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Int {
        var options: [String: Any] = [:]
        options["controlStyle"] = controlStyle
        options["inclusiveRange"] = inclusiveRange
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, controlStyle: IntentParameter<Value>.IntControlStyle = .stepper, inclusiveRange: IntentParameter<Value>.InclusiveRange<Value.ValueType>? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Int {
        var options: [String: Any] = [:]
        options["controlStyle"] = controlStyle
        options["inclusiveRange"] = inclusiveRange
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, controlStyle: IntentParameter<Value>.IntControlStyle = .stepper, inclusiveRange: IntentParameter<Value>.InclusiveRange<Value.ValueType>? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["controlStyle"] = controlStyle
        options["inclusiveRange"] = inclusiveRange
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, controlStyle: IntentParameter<Value>.IntControlStyle = .stepper, inclusiveRange: IntentParameter<Value>.InclusiveRange<Value.ValueType>? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["controlStyle"] = controlStyle
        options["inclusiveRange"] = inclusiveRange
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType == IntentCurrencyAmount {
    public convenience init(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, currencyCodes: [String] = [], inclusiveRange: IntentParameter<Value>.InclusiveRange<Decimal>? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["currencyCodes"] = currencyCodes
        options["inclusiveRange"] = inclusiveRange
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, currencyCodes: [String] = [], inclusiveRange: IntentParameter<Value>.InclusiveRange<Decimal>? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == IntentCurrencyAmount {
        var options: [String: Any] = [:]
        options["currencyCodes"] = currencyCodes
        options["inclusiveRange"] = inclusiveRange
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, currencyCodes: [String] = [], inclusiveRange: IntentParameter<Value>.InclusiveRange<Decimal>? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == IntentCurrencyAmount {
        var options: [String: Any] = [:]
        options["currencyCodes"] = currencyCodes
        options["inclusiveRange"] = inclusiveRange
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, currencyCodes: [String] = [], inclusiveRange: IntentParameter<Value>.InclusiveRange<Decimal>? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["currencyCodes"] = currencyCodes
        options["inclusiveRange"] = inclusiveRange
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, currencyCodes: [String] = [], inclusiveRange: IntentParameter<Value>.InclusiveRange<Decimal>? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["currencyCodes"] = currencyCodes
        options["inclusiveRange"] = inclusiveRange
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, currencyCodes: [String] = [], inclusiveRange: IntentParameter<Value>.InclusiveRange<Decimal>? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == IntentCurrencyAmount {
        var options: [String: Any] = [:]
        options["currencyCodes"] = currencyCodes
        options["inclusiveRange"] = inclusiveRange
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, currencyCodes: [String] = [], inclusiveRange: IntentParameter<Value>.InclusiveRange<Decimal>? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == IntentCurrencyAmount {
        var options: [String: Any] = [:]
        options["currencyCodes"] = currencyCodes
        options["inclusiveRange"] = inclusiveRange
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, currencyCodes: [String] = [], inclusiveRange: IntentParameter<Value>.InclusiveRange<Decimal>? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["currencyCodes"] = currencyCodes
        options["inclusiveRange"] = inclusiveRange
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, currencyCodes: [String] = [], inclusiveRange: IntentParameter<Value>.InclusiveRange<Decimal>? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["currencyCodes"] = currencyCodes
        options["inclusiveRange"] = inclusiveRange
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, currencyCodes: [String] = [], inclusiveRange: IntentParameter<Value>.InclusiveRange<Decimal>? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == IntentCurrencyAmount {
        var options: [String: Any] = [:]
        options["currencyCodes"] = currencyCodes
        options["inclusiveRange"] = inclusiveRange
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, currencyCodes: [String] = [], inclusiveRange: IntentParameter<Value>.InclusiveRange<Decimal>? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == IntentCurrencyAmount {
        var options: [String: Any] = [:]
        options["currencyCodes"] = currencyCodes
        options["inclusiveRange"] = inclusiveRange
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, currencyCodes: [String] = [], inclusiveRange: IntentParameter<Value>.InclusiveRange<Decimal>? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["currencyCodes"] = currencyCodes
        options["inclusiveRange"] = inclusiveRange
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType == Swift.Duration {
    public convenience init(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, defaultUnit: IntentParameter<Value>.DurationUnit? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultUnit"] = defaultUnit
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, defaultUnit: IntentParameter<Value>.DurationUnit? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultUnit"] = defaultUnit
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, defaultUnit: IntentParameter<Value>.DurationUnit? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Swift.Duration {
        var options: [String: Any] = [:]
        options["defaultUnit"] = defaultUnit
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(description: LocalizedStringResource? = nil, defaultUnit: IntentParameter<Value>.DurationUnit? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Swift.Duration {
        var options: [String: Any] = [:]
        options["defaultUnit"] = defaultUnit
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, defaultUnit: IntentParameter<Value>.DurationUnit? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultUnit"] = defaultUnit
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, defaultUnit: IntentParameter<Value>.DurationUnit? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultUnit"] = defaultUnit
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultUnit: IntentParameter<Value>.DurationUnit? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Swift.Duration {
        var options: [String: Any] = [:]
        options["defaultUnit"] = defaultUnit
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultUnit: IntentParameter<Value>.DurationUnit? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Swift.Duration {
        var options: [String: Any] = [:]
        options["defaultUnit"] = defaultUnit
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType == Bool {
    public convenience init(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, displayName: Bool.IntentDisplayName? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["displayName"] = displayName
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, displayName: Bool.IntentDisplayName? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["displayName"] = displayName
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, displayName: Bool.IntentDisplayName? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["displayName"] = displayName
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, displayName: Bool.IntentDisplayName? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["displayName"] = displayName
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType == CLPlacemark {
    public convenience init(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, displayStyle: IntentParameter<Value>.PlacemarkDisplayStyle = .name, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["displayStyle"] = displayStyle
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, displayStyle: IntentParameter<Value>.PlacemarkDisplayStyle = .name, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == CLPlacemark {
        var options: [String: Any] = [:]
        options["displayStyle"] = displayStyle
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, displayStyle: IntentParameter<Value>.PlacemarkDisplayStyle = .name, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == CLPlacemark {
        var options: [String: Any] = [:]
        options["displayStyle"] = displayStyle
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, displayStyle: IntentParameter<Value>.PlacemarkDisplayStyle = .name, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["displayStyle"] = displayStyle
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, displayStyle: IntentParameter<Value>.PlacemarkDisplayStyle = .name, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["displayStyle"] = displayStyle
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, displayStyle: IntentParameter<Value>.PlacemarkDisplayStyle = .name, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == CLPlacemark {
        var options: [String: Any] = [:]
        options["displayStyle"] = displayStyle
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, displayStyle: IntentParameter<Value>.PlacemarkDisplayStyle = .name, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == CLPlacemark {
        var options: [String: Any] = [:]
        options["displayStyle"] = displayStyle
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, displayStyle: IntentParameter<Value>.PlacemarkDisplayStyle = .name, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["displayStyle"] = displayStyle
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, displayStyle: IntentParameter<Value>.PlacemarkDisplayStyle = .name, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["displayStyle"] = displayStyle
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, displayStyle: IntentParameter<Value>.PlacemarkDisplayStyle = .name, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == CLPlacemark {
        var options: [String: Any] = [:]
        options["displayStyle"] = displayStyle
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, displayStyle: IntentParameter<Value>.PlacemarkDisplayStyle = .name, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == CLPlacemark {
        var options: [String: Any] = [:]
        options["displayStyle"] = displayStyle
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, displayStyle: IntentParameter<Value>.PlacemarkDisplayStyle = .name, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["displayStyle"] = displayStyle
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType == String {
    public convenience init(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, inputOptions: String.IntentInputOptions? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["inputOptions"] = inputOptions
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, inputOptions: String.IntentInputOptions? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["inputOptions"] = inputOptions
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, inputOptions: String.IntentInputOptions? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == String {
        var options: [String: Any] = [:]
        options["inputOptions"] = inputOptions
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(description: LocalizedStringResource? = nil, inputOptions: String.IntentInputOptions? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == String {
        var options: [String: Any] = [:]
        options["inputOptions"] = inputOptions
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, inputOptions: String.IntentInputOptions? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["inputOptions"] = inputOptions
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, inputOptions: String.IntentInputOptions? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["inputOptions"] = inputOptions
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, inputOptions: String.IntentInputOptions? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == String {
        var options: [String: Any] = [:]
        options["inputOptions"] = inputOptions
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, inputOptions: String.IntentInputOptions? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == String {
        var options: [String: Any] = [:]
        options["inputOptions"] = inputOptions
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType == Date {
    public convenience init(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, kind: IntentParameter<Value>.DateKind = .dateTime, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["kind"] = kind
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, kind: IntentParameter<Value>.DateKind = .dateTime, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Date {
        var options: [String: Any] = [:]
        options["kind"] = kind
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, kind: IntentParameter<Value>.DateKind = .dateTime, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Date {
        var options: [String: Any] = [:]
        options["kind"] = kind
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, kind: IntentParameter<Value>.DateKind = .dateTime, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["kind"] = kind
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, kind: IntentParameter<Value>.DateKind = .dateTime, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["kind"] = kind
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, kind: IntentParameter<Value>.DateKind = .dateTime, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Date {
        var options: [String: Any] = [:]
        options["kind"] = kind
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, kind: IntentParameter<Value>.DateKind = .dateTime, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Date {
        var options: [String: Any] = [:]
        options["kind"] = kind
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, kind: IntentParameter<Value>.DateKind = .dateTime, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["kind"] = kind
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, kind: IntentParameter<Value>.DateKind = .dateTime, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["kind"] = kind
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, kind: IntentParameter<Value>.DateKind = .dateTime, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Date {
        var options: [String: Any] = [:]
        options["kind"] = kind
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, kind: IntentParameter<Value>.DateKind = .dateTime, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Date {
        var options: [String: Any] = [:]
        options["kind"] = kind
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, kind: IntentParameter<Value>.DateKind = .dateTime, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["kind"] = kind
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType == DateComponents {
    public convenience init(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, kind: IntentParameter<Value>.DateKind = .dateTime, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["kind"] = kind
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, kind: IntentParameter<Value>.DateKind = .dateTime, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == DateComponents {
        var options: [String: Any] = [:]
        options["kind"] = kind
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, kind: IntentParameter<Value>.DateKind = .dateTime, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == DateComponents {
        var options: [String: Any] = [:]
        options["kind"] = kind
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, kind: IntentParameter<Value>.DateKind = .dateTime, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["kind"] = kind
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, kind: IntentParameter<Value>.DateKind = .dateTime, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["kind"] = kind
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, kind: IntentParameter<Value>.DateKind = .dateTime, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == DateComponents {
        var options: [String: Any] = [:]
        options["kind"] = kind
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, kind: IntentParameter<Value>.DateKind = .dateTime, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == DateComponents {
        var options: [String: Any] = [:]
        options["kind"] = kind
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, kind: IntentParameter<Value>.DateKind = .dateTime, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["kind"] = kind
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, kind: IntentParameter<Value>.DateKind = .dateTime, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["kind"] = kind
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, kind: IntentParameter<Value>.DateKind = .dateTime, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == DateComponents {
        var options: [String: Any] = [:]
        options["kind"] = kind
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, kind: IntentParameter<Value>.DateKind = .dateTime, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == DateComponents {
        var options: [String: Any] = [:]
        options["kind"] = kind
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, kind: IntentParameter<Value>.DateKind = .dateTime, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["kind"] = kind
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType == IntentPerson {
    public convenience init(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, mode: IntentPerson.ParameterMode = .contact, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["mode"] = mode
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, mode: IntentPerson.ParameterMode = .contact, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == IntentPerson {
        var options: [String: Any] = [:]
        options["mode"] = mode
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, mode: IntentPerson.ParameterMode = .contact, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == IntentPerson {
        var options: [String: Any] = [:]
        options["mode"] = mode
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, mode: IntentPerson.ParameterMode = .contact, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["mode"] = mode
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, mode: IntentPerson.ParameterMode = .contact, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["mode"] = mode
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, mode: IntentPerson.ParameterMode = .contact, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == IntentPerson {
        var options: [String: Any] = [:]
        options["mode"] = mode
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, mode: IntentPerson.ParameterMode = .contact, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == IntentPerson {
        var options: [String: Any] = [:]
        options["mode"] = mode
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, mode: IntentPerson.ParameterMode = .contact, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["mode"] = mode
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, mode: IntentPerson.ParameterMode = .contact, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["mode"] = mode
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, mode: IntentPerson.ParameterMode = .contact, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == IntentPerson {
        var options: [String: Any] = [:]
        options["mode"] = mode
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, mode: IntentPerson.ParameterMode = .contact, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == IntentPerson {
        var options: [String: Any] = [:]
        options["mode"] = mode
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, mode: IntentPerson.ParameterMode = .contact, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["mode"] = mode
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.UnwrappedType : Collection, Value.ValueType == IntentPerson {
    public convenience init(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, mode: IntentPerson.ParameterMode = .contact, size: IntentCollectionSize, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["mode"] = mode
        options["size"] = size
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: nil, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, mode: IntentPerson.ParameterMode = .contact, size: [IntentWidgetFamily : IntentCollectionSize], inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["mode"] = mode
        options["size"] = size
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: nil, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, mode: IntentPerson.ParameterMode = .contact, size: IntentCollectionSize, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["mode"] = mode
        options["size"] = size
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: nil, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, mode: IntentPerson.ParameterMode = .contact, size: [IntentWidgetFamily : IntentCollectionSize], inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["mode"] = mode
        options["size"] = size
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: nil, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, mode: IntentPerson.ParameterMode = .contact, size: IntentCollectionSize, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["mode"] = mode
        options["size"] = size
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: nil, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, mode: IntentPerson.ParameterMode = .contact, size: [IntentWidgetFamily : IntentCollectionSize], inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["mode"] = mode
        options["size"] = size
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: nil, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter {
    public convenience init(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        let options: [String: Any] = [:]
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, Value.ValueType == OptionsProvider.DefaultValue.ValueType {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, Value.ValueType == OptionsProvider.DefaultValue.ValueType {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        let options: [String: Any] = [:]
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, Value.ValueType == OptionsProvider.DefaultValue.ValueType {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, Value.ValueType == OptionsProvider.DefaultValue.ValueType {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        let options: [String: Any] = [:]
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, Value.ValueType == OptionsProvider.DefaultValue.ValueType {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, Value.ValueType == OptionsProvider.DefaultValue.ValueType {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        let options: [String: Any] = [:]
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, Value.ValueType == OptionsProvider.DefaultValue.ValueType {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, Value.ValueType == OptionsProvider.DefaultValue.ValueType {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType == AttributedString {
    public convenience init(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        let options: [String: Any] = [:]
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == AttributedString {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == AttributedString {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        let options: [String: Any] = [:]
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == AttributedString {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == AttributedString {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType : Decodable, Value.ValueType : Encodable {
    public convenience init(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        let options: [String: Any] = [:]
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, Value.ValueType == OptionsProvider.DefaultValue.ValueType {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, Value.ValueType == OptionsProvider.DefaultValue.ValueType {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        let options: [String: Any] = [:]
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, Value.ValueType == OptionsProvider.DefaultValue.ValueType {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, Value.ValueType == OptionsProvider.DefaultValue.ValueType {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType == URL {
    public convenience init(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        let options: [String: Any] = [:]
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == URL {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == URL {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        let options: [String: Any] = [:]
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == URL {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == URL {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.UnwrappedType : Collection, Value.ValueType == URL {
    public convenience init(description: LocalizedStringResource? = nil, default defaultValue: [Value.ValueType?], requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        let options: [String: Any] = [:]
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, default defaultValue: [Value.ValueType?], requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: [Value.ValueType?], requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        let options: [String: Any] = [:]
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: [Value.ValueType?], requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType == IntentPaymentMethod {
    public convenience init(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        let options: [String: Any] = [:]
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == IntentPaymentMethod {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == IntentPaymentMethod {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        let options: [String: Any] = [:]
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == IntentPaymentMethod {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == IntentPaymentMethod {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        let options: [String: Any] = [:]
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == IntentPaymentMethod {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == IntentPaymentMethod {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType : AppEntity {
    public convenience init(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, requestDisambiguationDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        let options: [String: Any] = [:]
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: requestDisambiguationDialog, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, requestDisambiguationDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, Value.ValueType == OptionsProvider.DefaultValue.ValueType {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: requestDisambiguationDialog, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, requestDisambiguationDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, Value.ValueType == OptionsProvider.DefaultValue.ValueType {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: requestDisambiguationDialog, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Query>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, requestDisambiguationDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, query: Query) where Query : EntityQuery, Value.ValueType == Query.Entity {
        var options: [String: Any] = [:]
        options["query"] = query
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: requestDisambiguationDialog, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, requestDisambiguationDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: requestDisambiguationDialog, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, requestDisambiguationDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, Value.ValueType == OptionsProvider.DefaultValue.ValueType {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: requestDisambiguationDialog, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, requestDisambiguationDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, Value.ValueType == OptionsProvider.DefaultValue.ValueType {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: requestDisambiguationDialog, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Query>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, requestDisambiguationDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, query: Query) where Query : EntityQuery, Value.ValueType == Query.Entity {
        var options: [String: Any] = [:]
        options["query"] = query
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: requestDisambiguationDialog, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, requestDisambiguationDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: requestDisambiguationDialog, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    @available(*, deprecated)
    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, requestDisambiguationDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, Value.ValueType == OptionsProvider.DefaultValue.ValueType {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: requestDisambiguationDialog, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    @available(*, deprecated)
    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, requestDisambiguationDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, Value.ValueType == OptionsProvider.DefaultValue.ValueType {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: requestDisambiguationDialog, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType : AppEntity, Value.ValueType : AppEnum {
    public convenience init(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, requestDisambiguationDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, supportedValues: [Value.ValueType] = Array(Value.ValueType.allCases)) {
        var options: [String: Any] = [:]
        options["supportedValues"] = supportedValues
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: requestDisambiguationDialog, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, requestDisambiguationDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, supportedValues: [Value.ValueType] = Array(Value.ValueType.allCases), optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, Value.ValueType == OptionsProvider.DefaultValue.ValueType {
        var options: [String: Any] = [:]
        options["supportedValues"] = supportedValues
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: requestDisambiguationDialog, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, requestDisambiguationDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, supportedValues: [Value.ValueType] = Array(Value.ValueType.allCases), @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["supportedValues"] = supportedValues
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: requestDisambiguationDialog, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, requestDisambiguationDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, supportedValues: [Value.ValueType] = Array(Value.ValueType.allCases)) {
        var options: [String: Any] = [:]
        options["supportedValues"] = supportedValues
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: requestDisambiguationDialog, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, requestDisambiguationDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, supportedValues: [Value.ValueType] = Array(Value.ValueType.allCases), optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, Value.ValueType == OptionsProvider.DefaultValue.ValueType {
        var options: [String: Any] = [:]
        options["supportedValues"] = supportedValues
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: requestDisambiguationDialog, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, requestDisambiguationDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, supportedValues: [Value.ValueType] = Array(Value.ValueType.allCases), @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["supportedValues"] = supportedValues
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: requestDisambiguationDialog, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType : AppEnum {
    public convenience init(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, requestDisambiguationDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, supportedValues: [Value.ValueType] = Array(Value.ValueType.allCases)) {
        var options: [String: Any] = [:]
        options["supportedValues"] = supportedValues
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: requestDisambiguationDialog, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, requestDisambiguationDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, supportedValues: [Value.ValueType] = Array(Value.ValueType.allCases), optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, Value.ValueType == OptionsProvider.DefaultValue.ValueType {
        var options: [String: Any] = [:]
        options["supportedValues"] = supportedValues
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: requestDisambiguationDialog, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, requestDisambiguationDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, supportedValues: [Value.ValueType] = Array(Value.ValueType.allCases), @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["supportedValues"] = supportedValues
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: requestDisambiguationDialog, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, requestDisambiguationDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, supportedValues: [Value.ValueType] = Array(Value.ValueType.allCases)) {
        var options: [String: Any] = [:]
        options["supportedValues"] = supportedValues
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: requestDisambiguationDialog, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, requestDisambiguationDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, supportedValues: [Value.ValueType] = Array(Value.ValueType.allCases), optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, Value.ValueType == OptionsProvider.DefaultValue.ValueType {
        var options: [String: Any] = [:]
        options["supportedValues"] = supportedValues
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: requestDisambiguationDialog, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil, requestDisambiguationDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, supportedValues: [Value.ValueType] = Array(Value.ValueType.allCases), @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["supportedValues"] = supportedValues
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: requestDisambiguationDialog, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.UnwrappedType : Collection, Value.ValueType : AppEntity {
    public convenience init(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, size: IntentCollectionSize, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["size"] = size
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: nil, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, size: [IntentWidgetFamily : IntentCollectionSize], inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["size"] = size
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: nil, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Query>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, size: IntentCollectionSize, inputConnectionBehavior: InputConnectionBehavior = .default, query: Query) where Query : EntityQuery, Value.ValueType == Query.Entity {
        var options: [String: Any] = [:]
        options["size"] = size
        options["query"] = query
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: nil, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Query>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, size: [IntentWidgetFamily : IntentCollectionSize], inputConnectionBehavior: InputConnectionBehavior = .default, query: Query) where Query : EntityQuery, Value.ValueType == Query.Entity {
        var options: [String: Any] = [:]
        options["size"] = size
        options["query"] = query
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: nil, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, size: IntentCollectionSize, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["size"] = size
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: nil, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, size: [IntentWidgetFamily : IntentCollectionSize], inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["size"] = size
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: nil, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, size: IntentCollectionSize, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["size"] = size
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: nil, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, size: [IntentWidgetFamily : IntentCollectionSize], inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["size"] = size
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: nil, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Query>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, size: IntentCollectionSize, inputConnectionBehavior: InputConnectionBehavior = .default, query: Query) where Query : EntityQuery, Value.ValueType == Query.Entity {
        var options: [String: Any] = [:]
        options["size"] = size
        options["query"] = query
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: nil, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Query>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, size: [IntentWidgetFamily : IntentCollectionSize], inputConnectionBehavior: InputConnectionBehavior = .default, query: Query) where Query : EntityQuery, Value.ValueType == Query.Entity {
        var options: [String: Any] = [:]
        options["size"] = size
        options["query"] = query
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: nil, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, size: IntentCollectionSize, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["size"] = size
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: nil, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, size: [IntentWidgetFamily : IntentCollectionSize], inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["size"] = size
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: nil, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.UnwrappedType : Collection {
    public convenience init(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, size: IntentCollectionSize, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["size"] = size
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: nil, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, size: [IntentWidgetFamily : IntentCollectionSize], inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["size"] = size
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: nil, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, size: IntentCollectionSize, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["size"] = size
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: nil, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, size: [IntentWidgetFamily : IntentCollectionSize], inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["size"] = size
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: nil, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType == IntentFile {
    public convenience init(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, supportedContentTypes: [UTType] = [UTType.item], requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["supportedContentTypes"] = supportedContentTypes
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, supportedContentTypes: [UTType] = [UTType.item], requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == IntentFile {
        var options: [String: Any] = [:]
        options["supportedContentTypes"] = supportedContentTypes
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, supportedContentTypes: [UTType] = [UTType.item], requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == IntentFile {
        var options: [String: Any] = [:]
        options["supportedContentTypes"] = supportedContentTypes
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, supportedContentTypes: [UTType] = [UTType.item], requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["supportedContentTypes"] = supportedContentTypes
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, supportedContentTypes: [UTType] = [UTType.item], requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["supportedContentTypes"] = supportedContentTypes
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, supportedContentTypes: [UTType] = [UTType.item], requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == IntentFile {
        var options: [String: Any] = [:]
        options["supportedContentTypes"] = supportedContentTypes
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, supportedContentTypes: [UTType] = [UTType.item], requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == IntentFile {
        var options: [String: Any] = [:]
        options["supportedContentTypes"] = supportedContentTypes
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, supportedContentTypes: [UTType] = [UTType.item], requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["supportedContentTypes"] = supportedContentTypes
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    @available(*, deprecated)
    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, supportedTypeIdentifiers: [String] = ["public.item"], requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["supportedTypeIdentifiers"] = supportedTypeIdentifiers
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    @available(*, deprecated)
    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, supportedTypeIdentifiers: [String] = ["public.item"], requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["supportedTypeIdentifiers"] = supportedTypeIdentifiers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    @available(*, deprecated)
    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, supportedTypeIdentifiers: [String] = ["public.item"], requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == IntentFile {
        var options: [String: Any] = [:]
        options["supportedTypeIdentifiers"] = supportedTypeIdentifiers
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    @available(*, deprecated)
    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, supportedTypeIdentifiers: [String] = ["public.item"], requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == IntentFile {
        var options: [String: Any] = [:]
        options["supportedTypeIdentifiers"] = supportedTypeIdentifiers
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType : FileEntity {
    public convenience init(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, supportedContentTypes: [UTType]? = nil, requestValueDialog: IntentDialog? = nil, requestDisambiguationDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["supportedContentTypes"] = supportedContentTypes
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: requestDisambiguationDialog, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, supportedContentTypes: [UTType]? = nil, requestValueDialog: IntentDialog? = nil, requestDisambiguationDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, Value.ValueType == OptionsProvider.DefaultValue.ValueType {
        var options: [String: Any] = [:]
        options["supportedContentTypes"] = supportedContentTypes
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: requestDisambiguationDialog, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, supportedContentTypes: [UTType]? = nil, requestValueDialog: IntentDialog? = nil, requestDisambiguationDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, Value.ValueType == OptionsProvider.DefaultValue.ValueType {
        var options: [String: Any] = [:]
        options["supportedContentTypes"] = supportedContentTypes
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: requestDisambiguationDialog, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Query>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, supportedContentTypes: [UTType]? = nil, requestValueDialog: IntentDialog? = nil, requestDisambiguationDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, query: Query) where Query : EntityQuery, Value.ValueType == Query.Entity {
        var options: [String: Any] = [:]
        options["supportedContentTypes"] = supportedContentTypes
        options["query"] = query
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: requestDisambiguationDialog, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, supportedContentTypes: [UTType]? = nil, requestValueDialog: IntentDialog? = nil, requestDisambiguationDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["supportedContentTypes"] = supportedContentTypes
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: requestDisambiguationDialog, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, supportedContentTypes: [UTType]? = nil, requestValueDialog: IntentDialog? = nil, requestDisambiguationDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["supportedContentTypes"] = supportedContentTypes
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: requestDisambiguationDialog, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, supportedContentTypes: [UTType]? = nil, requestValueDialog: IntentDialog? = nil, requestDisambiguationDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, Value.ValueType == OptionsProvider.DefaultValue.ValueType {
        var options: [String: Any] = [:]
        options["supportedContentTypes"] = supportedContentTypes
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: requestDisambiguationDialog, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, supportedContentTypes: [UTType]? = nil, requestValueDialog: IntentDialog? = nil, requestDisambiguationDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, Value.ValueType == OptionsProvider.DefaultValue.ValueType {
        var options: [String: Any] = [:]
        options["supportedContentTypes"] = supportedContentTypes
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: requestDisambiguationDialog, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Query>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, supportedContentTypes: [UTType]? = nil, requestValueDialog: IntentDialog? = nil, requestDisambiguationDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, query: Query) where Query : EntityQuery, Value.ValueType == Query.Entity {
        var options: [String: Any] = [:]
        options["supportedContentTypes"] = supportedContentTypes
        options["query"] = query
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: requestDisambiguationDialog, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, supportedContentTypes: [UTType]? = nil, requestValueDialog: IntentDialog? = nil, requestDisambiguationDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["supportedContentTypes"] = supportedContentTypes
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog, requestDisambiguationDialog: requestDisambiguationDialog, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.UnwrappedType : Collection, Value.ValueType : FileEntity {
    public convenience init(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, supportedContentTypes: [UTType]? = nil, size: IntentCollectionSize, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["supportedContentTypes"] = supportedContentTypes
        options["size"] = size
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: nil, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, supportedContentTypes: [UTType]? = nil, size: [IntentWidgetFamily : IntentCollectionSize], inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["supportedContentTypes"] = supportedContentTypes
        options["size"] = size
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: nil, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Query>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, supportedContentTypes: [UTType]? = nil, size: IntentCollectionSize, inputConnectionBehavior: InputConnectionBehavior = .default, query: Query) where Query : EntityQuery, Value.ValueType == Query.Entity {
        var options: [String: Any] = [:]
        options["supportedContentTypes"] = supportedContentTypes
        options["size"] = size
        options["query"] = query
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: nil, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Query>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, supportedContentTypes: [UTType]? = nil, size: [IntentWidgetFamily : IntentCollectionSize], inputConnectionBehavior: InputConnectionBehavior = .default, query: Query) where Query : EntityQuery, Value.ValueType == Query.Entity {
        var options: [String: Any] = [:]
        options["supportedContentTypes"] = supportedContentTypes
        options["size"] = size
        options["query"] = query
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: nil, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, supportedContentTypes: [UTType]? = nil, size: IntentCollectionSize, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["supportedContentTypes"] = supportedContentTypes
        options["size"] = size
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: nil, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, supportedContentTypes: [UTType]? = nil, size: [IntentWidgetFamily : IntentCollectionSize], inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["supportedContentTypes"] = supportedContentTypes
        options["size"] = size
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue, requestValueDialog: nil, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, supportedContentTypes: [UTType]? = nil, size: IntentCollectionSize, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["supportedContentTypes"] = supportedContentTypes
        options["size"] = size
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: nil, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, supportedContentTypes: [UTType]? = nil, size: [IntentWidgetFamily : IntentCollectionSize], inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["supportedContentTypes"] = supportedContentTypes
        options["size"] = size
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: nil, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Query>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, supportedContentTypes: [UTType]? = nil, size: IntentCollectionSize, inputConnectionBehavior: InputConnectionBehavior = .default, query: Query) where Query : EntityQuery, Value.ValueType == Query.Entity {
        var options: [String: Any] = [:]
        options["supportedContentTypes"] = supportedContentTypes
        options["size"] = size
        options["query"] = query
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: nil, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Query>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, supportedContentTypes: [UTType]? = nil, size: [IntentWidgetFamily : IntentCollectionSize], inputConnectionBehavior: InputConnectionBehavior = .default, query: Query) where Query : EntityQuery, Value.ValueType == Query.Entity {
        var options: [String: Any] = [:]
        options["supportedContentTypes"] = supportedContentTypes
        options["size"] = size
        options["query"] = query
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: nil, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, supportedContentTypes: [UTType]? = nil, size: IntentCollectionSize, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["supportedContentTypes"] = supportedContentTypes
        options["size"] = size
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: nil, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil, supportedContentTypes: [UTType]? = nil, size: [IntentWidgetFamily : IntentCollectionSize], inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["supportedContentTypes"] = supportedContentTypes
        options["size"] = size
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue, requestValueDialog: nil, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType == Measurement<UnitDuration> {
    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Duration? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitDuration>(value: $0, unit: defaultUnit?._dimension ?? UnitDuration.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Duration? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitDuration>(value: $0, unit: defaultUnit?._dimension ?? UnitDuration.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Duration, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitDuration>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Duration, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitDuration>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitDuration> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitDuration> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Duration? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitDuration>(value: $0, unit: defaultUnit?._dimension ?? UnitDuration.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Duration? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitDuration>(value: $0, unit: defaultUnit?._dimension ?? UnitDuration.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Duration, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitDuration>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Duration, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitDuration>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitDuration> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitDuration> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType == Measurement<UnitEnergy> {
    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Energy? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitEnergy>(value: $0, unit: defaultUnit?._dimension ?? UnitEnergy.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Energy? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitEnergy>(value: $0, unit: defaultUnit?._dimension ?? UnitEnergy.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Energy, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitEnergy>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Energy, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitEnergy>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitEnergy> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitEnergy> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Energy? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitEnergy>(value: $0, unit: defaultUnit?._dimension ?? UnitEnergy.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Energy? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitEnergy>(value: $0, unit: defaultUnit?._dimension ?? UnitEnergy.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Energy, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitEnergy>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Energy, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitEnergy>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitEnergy> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitEnergy> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType == Measurement<UnitLength> {
    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Length? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitLength>(value: $0, unit: defaultUnit?._dimension ?? UnitLength.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Length? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitLength>(value: $0, unit: defaultUnit?._dimension ?? UnitLength.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Length, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitLength>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Length, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitLength>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitLength> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitLength> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Length? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitLength>(value: $0, unit: defaultUnit?._dimension ?? UnitLength.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Length? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitLength>(value: $0, unit: defaultUnit?._dimension ?? UnitLength.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Length, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitLength>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Length, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitLength>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitLength> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitLength> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType == Measurement<UnitMass> {
    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Mass? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitMass>(value: $0, unit: defaultUnit?._dimension ?? UnitMass.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Mass? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitMass>(value: $0, unit: defaultUnit?._dimension ?? UnitMass.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Mass, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitMass>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Mass, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitMass>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitMass> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitMass> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Mass? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitMass>(value: $0, unit: defaultUnit?._dimension ?? UnitMass.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Mass? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitMass>(value: $0, unit: defaultUnit?._dimension ?? UnitMass.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Mass, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitMass>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Mass, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitMass>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitMass> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitMass> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType == Measurement<UnitSpeed> {
    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Speed? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitSpeed>(value: $0, unit: defaultUnit?._dimension ?? UnitSpeed.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Speed? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitSpeed>(value: $0, unit: defaultUnit?._dimension ?? UnitSpeed.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Speed, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitSpeed>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Speed, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitSpeed>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitSpeed> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitSpeed> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Speed? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitSpeed>(value: $0, unit: defaultUnit?._dimension ?? UnitSpeed.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Speed? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitSpeed>(value: $0, unit: defaultUnit?._dimension ?? UnitSpeed.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Speed, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitSpeed>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Speed, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitSpeed>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitSpeed> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitSpeed> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType == Measurement<UnitTemperature> {
    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Temperature? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitTemperature>(value: $0, unit: defaultUnit?._dimension ?? UnitTemperature.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Temperature? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitTemperature>(value: $0, unit: defaultUnit?._dimension ?? UnitTemperature.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Temperature, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitTemperature>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Temperature, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitTemperature>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitTemperature> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitTemperature> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Temperature? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitTemperature>(value: $0, unit: defaultUnit?._dimension ?? UnitTemperature.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Temperature? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitTemperature>(value: $0, unit: defaultUnit?._dimension ?? UnitTemperature.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Temperature, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitTemperature>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Temperature, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitTemperature>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitTemperature> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitTemperature> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType == Measurement<UnitVolume> {
    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Volume? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitVolume>(value: $0, unit: defaultUnit?._dimension ?? UnitVolume.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Volume? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitVolume>(value: $0, unit: defaultUnit?._dimension ?? UnitVolume.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Volume, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitVolume>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Volume, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitVolume>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitVolume> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitVolume> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Volume? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitVolume>(value: $0, unit: defaultUnit?._dimension ?? UnitVolume.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Volume? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitVolume>(value: $0, unit: defaultUnit?._dimension ?? UnitVolume.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Volume, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitVolume>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Volume, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitVolume>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitVolume> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitVolume> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType == Measurement<UnitAcceleration> {
    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Acceleration? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitAcceleration>(value: $0, unit: defaultUnit?._dimension ?? UnitAcceleration.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Acceleration? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitAcceleration>(value: $0, unit: defaultUnit?._dimension ?? UnitAcceleration.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Acceleration, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitAcceleration>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Acceleration, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitAcceleration>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitAcceleration> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitAcceleration> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Acceleration? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitAcceleration>(value: $0, unit: defaultUnit?._dimension ?? UnitAcceleration.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Acceleration? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitAcceleration>(value: $0, unit: defaultUnit?._dimension ?? UnitAcceleration.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Acceleration, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitAcceleration>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Acceleration, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitAcceleration>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitAcceleration> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitAcceleration> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType == Measurement<UnitAngle> {
    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Angle? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitAngle>(value: $0, unit: defaultUnit?._dimension ?? UnitAngle.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Angle? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitAngle>(value: $0, unit: defaultUnit?._dimension ?? UnitAngle.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Angle, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitAngle>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Angle, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitAngle>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitAngle> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitAngle> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Angle? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitAngle>(value: $0, unit: defaultUnit?._dimension ?? UnitAngle.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Angle? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitAngle>(value: $0, unit: defaultUnit?._dimension ?? UnitAngle.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Angle, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitAngle>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Angle, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitAngle>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitAngle> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitAngle> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType == Measurement<UnitArea> {
    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Area? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitArea>(value: $0, unit: defaultUnit?._dimension ?? UnitArea.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Area? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitArea>(value: $0, unit: defaultUnit?._dimension ?? UnitArea.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Area, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitArea>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Area, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitArea>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitArea> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitArea> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Area? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitArea>(value: $0, unit: defaultUnit?._dimension ?? UnitArea.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Area? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitArea>(value: $0, unit: defaultUnit?._dimension ?? UnitArea.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Area, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitArea>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Area, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitArea>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitArea> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitArea> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType == Measurement<UnitConcentrationMass> {
    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.ConcentrationMass? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitConcentrationMass>(value: $0, unit: defaultUnit?._dimension ?? UnitConcentrationMass.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.ConcentrationMass? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitConcentrationMass>(value: $0, unit: defaultUnit?._dimension ?? UnitConcentrationMass.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.ConcentrationMass, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitConcentrationMass>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.ConcentrationMass, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitConcentrationMass>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitConcentrationMass> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitConcentrationMass> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.ConcentrationMass? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitConcentrationMass>(value: $0, unit: defaultUnit?._dimension ?? UnitConcentrationMass.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.ConcentrationMass? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitConcentrationMass>(value: $0, unit: defaultUnit?._dimension ?? UnitConcentrationMass.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.ConcentrationMass, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitConcentrationMass>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.ConcentrationMass, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitConcentrationMass>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitConcentrationMass> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitConcentrationMass> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType == Measurement<UnitDispersion> {
    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Dispersion? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitDispersion>(value: $0, unit: defaultUnit?._dimension ?? UnitDispersion.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Dispersion? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitDispersion>(value: $0, unit: defaultUnit?._dimension ?? UnitDispersion.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Dispersion, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitDispersion>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Dispersion, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitDispersion>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitDispersion> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitDispersion> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Dispersion? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitDispersion>(value: $0, unit: defaultUnit?._dimension ?? UnitDispersion.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Dispersion? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitDispersion>(value: $0, unit: defaultUnit?._dimension ?? UnitDispersion.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Dispersion, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitDispersion>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Dispersion, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitDispersion>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitDispersion> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitDispersion> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType == Measurement<UnitElectricCharge> {
    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.ElectricCharge? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitElectricCharge>(value: $0, unit: defaultUnit?._dimension ?? UnitElectricCharge.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.ElectricCharge? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitElectricCharge>(value: $0, unit: defaultUnit?._dimension ?? UnitElectricCharge.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.ElectricCharge, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitElectricCharge>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.ElectricCharge, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitElectricCharge>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitElectricCharge> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitElectricCharge> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.ElectricCharge? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitElectricCharge>(value: $0, unit: defaultUnit?._dimension ?? UnitElectricCharge.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.ElectricCharge? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitElectricCharge>(value: $0, unit: defaultUnit?._dimension ?? UnitElectricCharge.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.ElectricCharge, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitElectricCharge>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.ElectricCharge, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitElectricCharge>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitElectricCharge> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitElectricCharge> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType == Measurement<UnitElectricCurrent> {
    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.ElectricCurrent? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitElectricCurrent>(value: $0, unit: defaultUnit?._dimension ?? UnitElectricCurrent.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.ElectricCurrent? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitElectricCurrent>(value: $0, unit: defaultUnit?._dimension ?? UnitElectricCurrent.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.ElectricCurrent, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitElectricCurrent>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.ElectricCurrent, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitElectricCurrent>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitElectricCurrent> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitElectricCurrent> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.ElectricCurrent? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitElectricCurrent>(value: $0, unit: defaultUnit?._dimension ?? UnitElectricCurrent.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.ElectricCurrent? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitElectricCurrent>(value: $0, unit: defaultUnit?._dimension ?? UnitElectricCurrent.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.ElectricCurrent, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitElectricCurrent>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.ElectricCurrent, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitElectricCurrent>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitElectricCurrent> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitElectricCurrent> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType == Measurement<UnitElectricPotentialDifference> {
    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.ElectricPotentialDifference? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitElectricPotentialDifference>(value: $0, unit: defaultUnit?._dimension ?? UnitElectricPotentialDifference.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.ElectricPotentialDifference? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitElectricPotentialDifference>(value: $0, unit: defaultUnit?._dimension ?? UnitElectricPotentialDifference.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.ElectricPotentialDifference, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitElectricPotentialDifference>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.ElectricPotentialDifference, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitElectricPotentialDifference>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitElectricPotentialDifference> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitElectricPotentialDifference> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.ElectricPotentialDifference? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitElectricPotentialDifference>(value: $0, unit: defaultUnit?._dimension ?? UnitElectricPotentialDifference.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.ElectricPotentialDifference? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitElectricPotentialDifference>(value: $0, unit: defaultUnit?._dimension ?? UnitElectricPotentialDifference.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.ElectricPotentialDifference, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitElectricPotentialDifference>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.ElectricPotentialDifference, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitElectricPotentialDifference>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitElectricPotentialDifference> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitElectricPotentialDifference> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType == Measurement<UnitElectricResistance> {
    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.ElectricResistance? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitElectricResistance>(value: $0, unit: defaultUnit?._dimension ?? UnitElectricResistance.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.ElectricResistance? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitElectricResistance>(value: $0, unit: defaultUnit?._dimension ?? UnitElectricResistance.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.ElectricResistance, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitElectricResistance>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.ElectricResistance, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitElectricResistance>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitElectricResistance> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitElectricResistance> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.ElectricResistance? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitElectricResistance>(value: $0, unit: defaultUnit?._dimension ?? UnitElectricResistance.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.ElectricResistance? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitElectricResistance>(value: $0, unit: defaultUnit?._dimension ?? UnitElectricResistance.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.ElectricResistance, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitElectricResistance>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.ElectricResistance, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitElectricResistance>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitElectricResistance> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitElectricResistance> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType == Measurement<UnitFrequency> {
    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Frequency? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitFrequency>(value: $0, unit: defaultUnit?._dimension ?? UnitFrequency.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Frequency? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitFrequency>(value: $0, unit: defaultUnit?._dimension ?? UnitFrequency.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Frequency, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitFrequency>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Frequency, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitFrequency>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitFrequency> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitFrequency> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Frequency? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitFrequency>(value: $0, unit: defaultUnit?._dimension ?? UnitFrequency.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Frequency? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitFrequency>(value: $0, unit: defaultUnit?._dimension ?? UnitFrequency.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Frequency, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitFrequency>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Frequency, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitFrequency>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitFrequency> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitFrequency> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType == Measurement<UnitFuelEfficiency> {
    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.FuelEfficiency? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitFuelEfficiency>(value: $0, unit: defaultUnit?._dimension ?? UnitFuelEfficiency.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.FuelEfficiency? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitFuelEfficiency>(value: $0, unit: defaultUnit?._dimension ?? UnitFuelEfficiency.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.FuelEfficiency, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitFuelEfficiency>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.FuelEfficiency, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitFuelEfficiency>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitFuelEfficiency> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitFuelEfficiency> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.FuelEfficiency? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitFuelEfficiency>(value: $0, unit: defaultUnit?._dimension ?? UnitFuelEfficiency.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.FuelEfficiency? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitFuelEfficiency>(value: $0, unit: defaultUnit?._dimension ?? UnitFuelEfficiency.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.FuelEfficiency, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitFuelEfficiency>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.FuelEfficiency, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitFuelEfficiency>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitFuelEfficiency> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitFuelEfficiency> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType == Measurement<UnitIlluminance> {
    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Illuminance? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitIlluminance>(value: $0, unit: defaultUnit?._dimension ?? UnitIlluminance.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Illuminance? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitIlluminance>(value: $0, unit: defaultUnit?._dimension ?? UnitIlluminance.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Illuminance, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitIlluminance>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Illuminance, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitIlluminance>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitIlluminance> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitIlluminance> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Illuminance? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitIlluminance>(value: $0, unit: defaultUnit?._dimension ?? UnitIlluminance.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Illuminance? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitIlluminance>(value: $0, unit: defaultUnit?._dimension ?? UnitIlluminance.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Illuminance, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitIlluminance>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Illuminance, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitIlluminance>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitIlluminance> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitIlluminance> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType == Measurement<UnitInformationStorage> {
    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.InformationStorage? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitInformationStorage>(value: $0, unit: defaultUnit?._dimension ?? UnitInformationStorage.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.InformationStorage? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitInformationStorage>(value: $0, unit: defaultUnit?._dimension ?? UnitInformationStorage.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.InformationStorage, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitInformationStorage>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.InformationStorage, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitInformationStorage>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitInformationStorage> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitInformationStorage> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.InformationStorage? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitInformationStorage>(value: $0, unit: defaultUnit?._dimension ?? UnitInformationStorage.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.InformationStorage? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitInformationStorage>(value: $0, unit: defaultUnit?._dimension ?? UnitInformationStorage.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.InformationStorage, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitInformationStorage>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.InformationStorage, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitInformationStorage>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitInformationStorage> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitInformationStorage> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType == Measurement<UnitPower> {
    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Power? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitPower>(value: $0, unit: defaultUnit?._dimension ?? UnitPower.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Power? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitPower>(value: $0, unit: defaultUnit?._dimension ?? UnitPower.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Power, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitPower>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Power, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitPower>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitPower> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitPower> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Power? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitPower>(value: $0, unit: defaultUnit?._dimension ?? UnitPower.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Power? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitPower>(value: $0, unit: defaultUnit?._dimension ?? UnitPower.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Power, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitPower>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Power, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitPower>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitPower> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitPower> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType == Measurement<UnitPressure> {
    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Pressure? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitPressure>(value: $0, unit: defaultUnit?._dimension ?? UnitPressure.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Pressure? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitPressure>(value: $0, unit: defaultUnit?._dimension ?? UnitPressure.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Pressure, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitPressure>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Pressure, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: defaultValue.map { Measurement<UnitPressure>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitPressure> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitPressure> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Pressure? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitPressure>(value: $0, unit: defaultUnit?._dimension ?? UnitPressure.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, defaultUnit: IntentParameter<Value>.Pressure? = nil, defaultUnitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["defaultUnit"] = defaultUnit
        options["defaultUnitAdjustForLocale"] = defaultUnitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitPressure>(value: $0, unit: defaultUnit?._dimension ?? UnitPressure.baseUnit()) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Pressure, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitPressure>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, defaultValue: Double? = nil, unit: IntentParameter<Value>.Pressure, unitAdjustForLocale: Bool = false, supportsNegativeNumbers: Bool = true, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["defaultValue"] = defaultValue
        options["unit"] = unit
        options["unitAdjustForLocale"] = unitAdjustForLocale
        options["supportsNegativeNumbers"] = supportsNegativeNumbers
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: defaultValue.map { Measurement<UnitPressure>(value: $0, unit: unit._dimension) }, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitPressure> {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec, optionsProvider: OptionsProvider) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Measurement<UnitPressure> {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType == Calendar.RecurrenceRule {
    public convenience init(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        let options: [String: Any] = [:]
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Calendar.RecurrenceRule {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Calendar.RecurrenceRule {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        let options: [String: Any] = [:]
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider) where OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Calendar.RecurrenceRule {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec, OptionsProvider>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, optionsProvider: OptionsProvider, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification, OptionsProvider : DynamicOptionsProvider, OptionsProvider.DefaultValue.ValueType == Calendar.RecurrenceRule {
        var options: [String: Any] = [:]
        options["optionsProvider"] = optionsProvider
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init<Spec>(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default, @ResolverSpecificationBuilder<Value.UnwrappedType> resolvers: @escaping () -> Spec) where Spec : ResolverSpecification {
        var options: [String: Any] = [:]
        options["resolvers"] = Array(resolvers())
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension IntentParameter where Value.ValueType == StringSearchCriteria {
    public convenience init(description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        let options: [String: Any] = [:]
        self.init(_title: "", description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }

    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil, requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        let options: [String: Any] = [:]
        self.init(_title: title, description: description, defaultValue: nil, requestValueDialog: requestValueDialog, requestDisambiguationDialog: nil, inputConnectionBehavior: inputConnectionBehavior, options: options)
    }
}

extension ResolverSpecificationBuilder {
    public static func buildBlock<R0: Resolver>(_ r0: R0) -> Specification<Property, R0> {
        Specification([AnyHashable(r0)])
    }

    public static func buildBlock<R0: Resolver, R1: Resolver>(_ r0: R0, _ r1: R1) -> Specification<Property, R0, R1> {
        Specification([AnyHashable(r0), AnyHashable(r1)])
    }

    public static func buildBlock<R0: Resolver, R1: Resolver, R2: Resolver>(_ r0: R0, _ r1: R1, _ r2: R2) -> Specification<Property, R0, R1, R2> {
        Specification([AnyHashable(r0), AnyHashable(r1), AnyHashable(r2)])
    }

    public static func buildBlock<R0: Resolver, R1: Resolver, R2: Resolver, R3: Resolver>(_ r0: R0, _ r1: R1, _ r2: R2, _ r3: R3) -> Specification<Property, R0, R1, R2, R3> {
        Specification([AnyHashable(r0), AnyHashable(r1), AnyHashable(r2), AnyHashable(r3)])
    }

    public static func buildBlock<R0: Resolver, R1: Resolver, R2: Resolver, R3: Resolver, R4: Resolver>(_ r0: R0, _ r1: R1, _ r2: R2, _ r3: R3, _ r4: R4) -> Specification<Property, R0, R1, R2, R3, R4> {
        Specification([AnyHashable(r0), AnyHashable(r1), AnyHashable(r2), AnyHashable(r3), AnyHashable(r4)])
    }

    public static func buildBlock<R0: Resolver, R1: Resolver, R2: Resolver, R3: Resolver, R4: Resolver, R5: Resolver>(_ r0: R0, _ r1: R1, _ r2: R2, _ r3: R3, _ r4: R4, _ r5: R5) -> Specification<Property, R0, R1, R2, R3, R4, R5> {
        Specification([AnyHashable(r0), AnyHashable(r1), AnyHashable(r2), AnyHashable(r3), AnyHashable(r4), AnyHashable(r5)])
    }

    public static func buildBlock<R0: Resolver, R1: Resolver, R2: Resolver, R3: Resolver, R4: Resolver, R5: Resolver, R6: Resolver>(_ r0: R0, _ r1: R1, _ r2: R2, _ r3: R3, _ r4: R4, _ r5: R5, _ r6: R6) -> Specification<Property, R0, R1, R2, R3, R4, R5, R6> {
        Specification([AnyHashable(r0), AnyHashable(r1), AnyHashable(r2), AnyHashable(r3), AnyHashable(r4), AnyHashable(r5), AnyHashable(r6)])
    }

    public static func buildBlock<R0: Resolver, R1: Resolver, R2: Resolver, R3: Resolver, R4: Resolver, R5: Resolver, R6: Resolver, R7: Resolver>(_ r0: R0, _ r1: R1, _ r2: R2, _ r3: R3, _ r4: R4, _ r5: R5, _ r6: R6, _ r7: R7) -> Specification<Property, R0, R1, R2, R3, R4, R5, R6, R7> {
        Specification([AnyHashable(r0), AnyHashable(r1), AnyHashable(r2), AnyHashable(r3), AnyHashable(r4), AnyHashable(r5), AnyHashable(r6), AnyHashable(r7)])
    }

    public static func buildBlock<R0: Resolver, R1: Resolver, R2: Resolver, R3: Resolver, R4: Resolver, R5: Resolver, R6: Resolver, R7: Resolver, R8: Resolver>(_ r0: R0, _ r1: R1, _ r2: R2, _ r3: R3, _ r4: R4, _ r5: R5, _ r6: R6, _ r7: R7, _ r8: R8) -> Specification<Property, R0, R1, R2, R3, R4, R5, R6, R7, R8> {
        Specification([AnyHashable(r0), AnyHashable(r1), AnyHashable(r2), AnyHashable(r3), AnyHashable(r4), AnyHashable(r5), AnyHashable(r6), AnyHashable(r7), AnyHashable(r8)])
    }

    public static func buildBlock<R0: Resolver, R1: Resolver, R2: Resolver, R3: Resolver, R4: Resolver, R5: Resolver, R6: Resolver, R7: Resolver, R8: Resolver, R9: Resolver>(_ r0: R0, _ r1: R1, _ r2: R2, _ r3: R3, _ r4: R4, _ r5: R5, _ r6: R6, _ r7: R7, _ r8: R8, _ r9: R9) -> Specification<Property, R0, R1, R2, R3, R4, R5, R6, R7, R8, R9> {
        Specification([AnyHashable(r0), AnyHashable(r1), AnyHashable(r2), AnyHashable(r3), AnyHashable(r4), AnyHashable(r5), AnyHashable(r6), AnyHashable(r7), AnyHashable(r8), AnyHashable(r9)])
    }

    public static func buildBlock<R0: Resolver, R1: Resolver, R2: Resolver, R3: Resolver, R4: Resolver, R5: Resolver, R6: Resolver, R7: Resolver, R8: Resolver, R9: Resolver, R10: Resolver>(_ r0: R0, _ r1: R1, _ r2: R2, _ r3: R3, _ r4: R4, _ r5: R5, _ r6: R6, _ r7: R7, _ r8: R8, _ r9: R9, _ r10: R10) -> Specification<Property, R0, R1, R2, R3, R4, R5, R6, R7, R8, R9, R10> {
        Specification([AnyHashable(r0), AnyHashable(r1), AnyHashable(r2), AnyHashable(r3), AnyHashable(r4), AnyHashable(r5), AnyHashable(r6), AnyHashable(r7), AnyHashable(r8), AnyHashable(r9), AnyHashable(r10)])
    }

    public static func buildBlock<R0: Resolver, R1: Resolver, R2: Resolver, R3: Resolver, R4: Resolver, R5: Resolver, R6: Resolver, R7: Resolver, R8: Resolver, R9: Resolver, R10: Resolver, R11: Resolver>(_ r0: R0, _ r1: R1, _ r2: R2, _ r3: R3, _ r4: R4, _ r5: R5, _ r6: R6, _ r7: R7, _ r8: R8, _ r9: R9, _ r10: R10, _ r11: R11) -> Specification<Property, R0, R1, R2, R3, R4, R5, R6, R7, R8, R9, R10, R11> {
        Specification([AnyHashable(r0), AnyHashable(r1), AnyHashable(r2), AnyHashable(r3), AnyHashable(r4), AnyHashable(r5), AnyHashable(r6), AnyHashable(r7), AnyHashable(r8), AnyHashable(r9), AnyHashable(r10), AnyHashable(r11)])
    }

    public static func buildBlock<R0: Resolver, R1: Resolver, R2: Resolver, R3: Resolver, R4: Resolver, R5: Resolver, R6: Resolver, R7: Resolver, R8: Resolver, R9: Resolver, R10: Resolver, R11: Resolver, R12: Resolver>(_ r0: R0, _ r1: R1, _ r2: R2, _ r3: R3, _ r4: R4, _ r5: R5, _ r6: R6, _ r7: R7, _ r8: R8, _ r9: R9, _ r10: R10, _ r11: R11, _ r12: R12) -> Specification<Property, R0, R1, R2, R3, R4, R5, R6, R7, R8, R9, R10, R11, R12> {
        Specification([AnyHashable(r0), AnyHashable(r1), AnyHashable(r2), AnyHashable(r3), AnyHashable(r4), AnyHashable(r5), AnyHashable(r6), AnyHashable(r7), AnyHashable(r8), AnyHashable(r9), AnyHashable(r10), AnyHashable(r11), AnyHashable(r12)])
    }

    public static func buildBlock<R0: Resolver, R1: Resolver, R2: Resolver, R3: Resolver, R4: Resolver, R5: Resolver, R6: Resolver, R7: Resolver, R8: Resolver, R9: Resolver, R10: Resolver, R11: Resolver, R12: Resolver, R13: Resolver>(_ r0: R0, _ r1: R1, _ r2: R2, _ r3: R3, _ r4: R4, _ r5: R5, _ r6: R6, _ r7: R7, _ r8: R8, _ r9: R9, _ r10: R10, _ r11: R11, _ r12: R12, _ r13: R13) -> Specification<Property, R0, R1, R2, R3, R4, R5, R6, R7, R8, R9, R10, R11, R12, R13> {
        Specification([AnyHashable(r0), AnyHashable(r1), AnyHashable(r2), AnyHashable(r3), AnyHashable(r4), AnyHashable(r5), AnyHashable(r6), AnyHashable(r7), AnyHashable(r8), AnyHashable(r9), AnyHashable(r10), AnyHashable(r11), AnyHashable(r12), AnyHashable(r13)])
    }

    public static func buildBlock<R0: Resolver, R1: Resolver, R2: Resolver, R3: Resolver, R4: Resolver, R5: Resolver, R6: Resolver, R7: Resolver, R8: Resolver, R9: Resolver, R10: Resolver, R11: Resolver, R12: Resolver, R13: Resolver, R14: Resolver>(_ r0: R0, _ r1: R1, _ r2: R2, _ r3: R3, _ r4: R4, _ r5: R5, _ r6: R6, _ r7: R7, _ r8: R8, _ r9: R9, _ r10: R10, _ r11: R11, _ r12: R12, _ r13: R13, _ r14: R14) -> Specification<Property, R0, R1, R2, R3, R4, R5, R6, R7, R8, R9, R10, R11, R12, R13, R14> {
        Specification([AnyHashable(r0), AnyHashable(r1), AnyHashable(r2), AnyHashable(r3), AnyHashable(r4), AnyHashable(r5), AnyHashable(r6), AnyHashable(r7), AnyHashable(r8), AnyHashable(r9), AnyHashable(r10), AnyHashable(r11), AnyHashable(r12), AnyHashable(r13), AnyHashable(r14)])
    }
}

extension IntentPredictionsBuilder {
    public static func buildBlock<A0: IntentPredictionConfiguration, A1: IntentPredictionConfiguration>(_ a0: A0, _ a1: A1) -> TupleIntentPrediction<Intent, (A0, A1)>
    where A0.Intent == Intent, A1.Intent == Intent {
        TupleIntentPrediction(predictions: (a0, a1))
    }

    public static func buildBlock<A0: IntentPredictionConfiguration, A1: IntentPredictionConfiguration, A2: IntentPredictionConfiguration>(_ a0: A0, _ a1: A1, _ a2: A2) -> TupleIntentPrediction<Intent, (A0, A1, A2)>
    where A0.Intent == Intent, A1.Intent == Intent, A2.Intent == Intent {
        TupleIntentPrediction(predictions: (a0, a1, a2))
    }

    public static func buildBlock<A0: IntentPredictionConfiguration, A1: IntentPredictionConfiguration, A2: IntentPredictionConfiguration, A3: IntentPredictionConfiguration>(_ a0: A0, _ a1: A1, _ a2: A2, _ a3: A3) -> TupleIntentPrediction<Intent, (A0, A1, A2, A3)>
    where A0.Intent == Intent, A1.Intent == Intent, A2.Intent == Intent, A3.Intent == Intent {
        TupleIntentPrediction(predictions: (a0, a1, a2, a3))
    }

    public static func buildBlock<A0: IntentPredictionConfiguration, A1: IntentPredictionConfiguration, A2: IntentPredictionConfiguration, A3: IntentPredictionConfiguration, A4: IntentPredictionConfiguration>(_ a0: A0, _ a1: A1, _ a2: A2, _ a3: A3, _ a4: A4) -> TupleIntentPrediction<Intent, (A0, A1, A2, A3, A4)>
    where A0.Intent == Intent, A1.Intent == Intent, A2.Intent == Intent, A3.Intent == Intent, A4.Intent == Intent {
        TupleIntentPrediction(predictions: (a0, a1, a2, a3, a4))
    }

    public static func buildBlock<A0: IntentPredictionConfiguration, A1: IntentPredictionConfiguration, A2: IntentPredictionConfiguration, A3: IntentPredictionConfiguration, A4: IntentPredictionConfiguration, A5: IntentPredictionConfiguration>(_ a0: A0, _ a1: A1, _ a2: A2, _ a3: A3, _ a4: A4, _ a5: A5) -> TupleIntentPrediction<Intent, (A0, A1, A2, A3, A4, A5)>
    where A0.Intent == Intent, A1.Intent == Intent, A2.Intent == Intent, A3.Intent == Intent, A4.Intent == Intent, A5.Intent == Intent {
        TupleIntentPrediction(predictions: (a0, a1, a2, a3, a4, a5))
    }

    public static func buildBlock<A0: IntentPredictionConfiguration, A1: IntentPredictionConfiguration, A2: IntentPredictionConfiguration, A3: IntentPredictionConfiguration, A4: IntentPredictionConfiguration, A5: IntentPredictionConfiguration, A6: IntentPredictionConfiguration>(_ a0: A0, _ a1: A1, _ a2: A2, _ a3: A3, _ a4: A4, _ a5: A5, _ a6: A6) -> TupleIntentPrediction<Intent, (A0, A1, A2, A3, A4, A5, A6)>
    where A0.Intent == Intent, A1.Intent == Intent, A2.Intent == Intent, A3.Intent == Intent, A4.Intent == Intent, A5.Intent == Intent, A6.Intent == Intent {
        TupleIntentPrediction(predictions: (a0, a1, a2, a3, a4, a5, a6))
    }

    public static func buildBlock<A0: IntentPredictionConfiguration, A1: IntentPredictionConfiguration, A2: IntentPredictionConfiguration, A3: IntentPredictionConfiguration, A4: IntentPredictionConfiguration, A5: IntentPredictionConfiguration, A6: IntentPredictionConfiguration, A7: IntentPredictionConfiguration>(_ a0: A0, _ a1: A1, _ a2: A2, _ a3: A3, _ a4: A4, _ a5: A5, _ a6: A6, _ a7: A7) -> TupleIntentPrediction<Intent, (A0, A1, A2, A3, A4, A5, A6, A7)>
    where A0.Intent == Intent, A1.Intent == Intent, A2.Intent == Intent, A3.Intent == Intent, A4.Intent == Intent, A5.Intent == Intent, A6.Intent == Intent, A7.Intent == Intent {
        TupleIntentPrediction(predictions: (a0, a1, a2, a3, a4, a5, a6, a7))
    }

    public static func buildBlock<A0: IntentPredictionConfiguration, A1: IntentPredictionConfiguration, A2: IntentPredictionConfiguration, A3: IntentPredictionConfiguration, A4: IntentPredictionConfiguration, A5: IntentPredictionConfiguration, A6: IntentPredictionConfiguration, A7: IntentPredictionConfiguration, A8: IntentPredictionConfiguration>(_ a0: A0, _ a1: A1, _ a2: A2, _ a3: A3, _ a4: A4, _ a5: A5, _ a6: A6, _ a7: A7, _ a8: A8) -> TupleIntentPrediction<Intent, (A0, A1, A2, A3, A4, A5, A6, A7, A8)>
    where A0.Intent == Intent, A1.Intent == Intent, A2.Intent == Intent, A3.Intent == Intent, A4.Intent == Intent, A5.Intent == Intent, A6.Intent == Intent, A7.Intent == Intent, A8.Intent == Intent {
        TupleIntentPrediction(predictions: (a0, a1, a2, a3, a4, a5, a6, a7, a8))
    }

    public static func buildBlock<A0: IntentPredictionConfiguration, A1: IntentPredictionConfiguration, A2: IntentPredictionConfiguration, A3: IntentPredictionConfiguration, A4: IntentPredictionConfiguration, A5: IntentPredictionConfiguration, A6: IntentPredictionConfiguration, A7: IntentPredictionConfiguration, A8: IntentPredictionConfiguration, A9: IntentPredictionConfiguration>(_ a0: A0, _ a1: A1, _ a2: A2, _ a3: A3, _ a4: A4, _ a5: A5, _ a6: A6, _ a7: A7, _ a8: A8, _ a9: A9) -> TupleIntentPrediction<Intent, (A0, A1, A2, A3, A4, A5, A6, A7, A8, A9)>
    where A0.Intent == Intent, A1.Intent == Intent, A2.Intent == Intent, A3.Intent == Intent, A4.Intent == Intent, A5.Intent == Intent, A6.Intent == Intent, A7.Intent == Intent, A8.Intent == Intent, A9.Intent == Intent {
        TupleIntentPrediction(predictions: (a0, a1, a2, a3, a4, a5, a6, a7, a8, a9))
    }

    public static func buildBlock<A0: IntentPredictionConfiguration, A1: IntentPredictionConfiguration, A2: IntentPredictionConfiguration, A3: IntentPredictionConfiguration, A4: IntentPredictionConfiguration, A5: IntentPredictionConfiguration, A6: IntentPredictionConfiguration, A7: IntentPredictionConfiguration, A8: IntentPredictionConfiguration, A9: IntentPredictionConfiguration, A10: IntentPredictionConfiguration>(_ a0: A0, _ a1: A1, _ a2: A2, _ a3: A3, _ a4: A4, _ a5: A5, _ a6: A6, _ a7: A7, _ a8: A8, _ a9: A9, _ a10: A10) -> TupleIntentPrediction<Intent, (A0, A1, A2, A3, A4, A5, A6, A7, A8, A9, A10)>
    where A0.Intent == Intent, A1.Intent == Intent, A2.Intent == Intent, A3.Intent == Intent, A4.Intent == Intent, A5.Intent == Intent, A6.Intent == Intent, A7.Intent == Intent, A8.Intent == Intent, A9.Intent == Intent, A10.Intent == Intent {
        TupleIntentPrediction(predictions: (a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10))
    }

    public static func buildBlock<A0: IntentPredictionConfiguration, A1: IntentPredictionConfiguration, A2: IntentPredictionConfiguration, A3: IntentPredictionConfiguration, A4: IntentPredictionConfiguration, A5: IntentPredictionConfiguration, A6: IntentPredictionConfiguration, A7: IntentPredictionConfiguration, A8: IntentPredictionConfiguration, A9: IntentPredictionConfiguration, A10: IntentPredictionConfiguration, A11: IntentPredictionConfiguration>(_ a0: A0, _ a1: A1, _ a2: A2, _ a3: A3, _ a4: A4, _ a5: A5, _ a6: A6, _ a7: A7, _ a8: A8, _ a9: A9, _ a10: A10, _ a11: A11) -> TupleIntentPrediction<Intent, (A0, A1, A2, A3, A4, A5, A6, A7, A8, A9, A10, A11)>
    where A0.Intent == Intent, A1.Intent == Intent, A2.Intent == Intent, A3.Intent == Intent, A4.Intent == Intent, A5.Intent == Intent, A6.Intent == Intent, A7.Intent == Intent, A8.Intent == Intent, A9.Intent == Intent, A10.Intent == Intent, A11.Intent == Intent {
        TupleIntentPrediction(predictions: (a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11))
    }

    public static func buildBlock<A0: IntentPredictionConfiguration, A1: IntentPredictionConfiguration, A2: IntentPredictionConfiguration, A3: IntentPredictionConfiguration, A4: IntentPredictionConfiguration, A5: IntentPredictionConfiguration, A6: IntentPredictionConfiguration, A7: IntentPredictionConfiguration, A8: IntentPredictionConfiguration, A9: IntentPredictionConfiguration, A10: IntentPredictionConfiguration, A11: IntentPredictionConfiguration, A12: IntentPredictionConfiguration>(_ a0: A0, _ a1: A1, _ a2: A2, _ a3: A3, _ a4: A4, _ a5: A5, _ a6: A6, _ a7: A7, _ a8: A8, _ a9: A9, _ a10: A10, _ a11: A11, _ a12: A12) -> TupleIntentPrediction<Intent, (A0, A1, A2, A3, A4, A5, A6, A7, A8, A9, A10, A11, A12)>
    where A0.Intent == Intent, A1.Intent == Intent, A2.Intent == Intent, A3.Intent == Intent, A4.Intent == Intent, A5.Intent == Intent, A6.Intent == Intent, A7.Intent == Intent, A8.Intent == Intent, A9.Intent == Intent, A10.Intent == Intent, A11.Intent == Intent, A12.Intent == Intent {
        TupleIntentPrediction(predictions: (a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12))
    }

    public static func buildBlock<A0: IntentPredictionConfiguration, A1: IntentPredictionConfiguration, A2: IntentPredictionConfiguration, A3: IntentPredictionConfiguration, A4: IntentPredictionConfiguration, A5: IntentPredictionConfiguration, A6: IntentPredictionConfiguration, A7: IntentPredictionConfiguration, A8: IntentPredictionConfiguration, A9: IntentPredictionConfiguration, A10: IntentPredictionConfiguration, A11: IntentPredictionConfiguration, A12: IntentPredictionConfiguration, A13: IntentPredictionConfiguration>(_ a0: A0, _ a1: A1, _ a2: A2, _ a3: A3, _ a4: A4, _ a5: A5, _ a6: A6, _ a7: A7, _ a8: A8, _ a9: A9, _ a10: A10, _ a11: A11, _ a12: A12, _ a13: A13) -> TupleIntentPrediction<Intent, (A0, A1, A2, A3, A4, A5, A6, A7, A8, A9, A10, A11, A12, A13)>
    where A0.Intent == Intent, A1.Intent == Intent, A2.Intent == Intent, A3.Intent == Intent, A4.Intent == Intent, A5.Intent == Intent, A6.Intent == Intent, A7.Intent == Intent, A8.Intent == Intent, A9.Intent == Intent, A10.Intent == Intent, A11.Intent == Intent, A12.Intent == Intent, A13.Intent == Intent {
        TupleIntentPrediction(predictions: (a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13))
    }

    public static func buildBlock<A0: IntentPredictionConfiguration, A1: IntentPredictionConfiguration, A2: IntentPredictionConfiguration, A3: IntentPredictionConfiguration, A4: IntentPredictionConfiguration, A5: IntentPredictionConfiguration, A6: IntentPredictionConfiguration, A7: IntentPredictionConfiguration, A8: IntentPredictionConfiguration, A9: IntentPredictionConfiguration, A10: IntentPredictionConfiguration, A11: IntentPredictionConfiguration, A12: IntentPredictionConfiguration, A13: IntentPredictionConfiguration, A14: IntentPredictionConfiguration>(_ a0: A0, _ a1: A1, _ a2: A2, _ a3: A3, _ a4: A4, _ a5: A5, _ a6: A6, _ a7: A7, _ a8: A8, _ a9: A9, _ a10: A10, _ a11: A11, _ a12: A12, _ a13: A13, _ a14: A14) -> TupleIntentPrediction<Intent, (A0, A1, A2, A3, A4, A5, A6, A7, A8, A9, A10, A11, A12, A13, A14)>
    where A0.Intent == Intent, A1.Intent == Intent, A2.Intent == Intent, A3.Intent == Intent, A4.Intent == Intent, A5.Intent == Intent, A6.Intent == Intent, A7.Intent == Intent, A8.Intent == Intent, A9.Intent == Intent, A10.Intent == Intent, A11.Intent == Intent, A12.Intent == Intent, A13.Intent == Intent, A14.Intent == Intent {
        TupleIntentPrediction(predictions: (a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14))
    }
}

extension IntentParameterDependency {
    public convenience init<V0, P0>(_ k0: KeyPath<Intent, P0>)
    where V0: _IntentValue & Sendable, P0: IntentParameter<V0> {
        self.init(keyPaths: [k0])
    }

    public convenience init<V0, P0, V1, P1>(_ k0: KeyPath<Intent, P0>, _ k1: KeyPath<Intent, P1>)
    where V0: _IntentValue & Sendable, P0: IntentParameter<V0>, V1: _IntentValue & Sendable, P1: IntentParameter<V1> {
        self.init(keyPaths: [k0, k1])
    }

    public convenience init<V0, P0, V1, P1, V2, P2>(_ k0: KeyPath<Intent, P0>, _ k1: KeyPath<Intent, P1>, _ k2: KeyPath<Intent, P2>)
    where V0: _IntentValue & Sendable, P0: IntentParameter<V0>, V1: _IntentValue & Sendable, P1: IntentParameter<V1>, V2: _IntentValue & Sendable, P2: IntentParameter<V2> {
        self.init(keyPaths: [k0, k1, k2])
    }

    public convenience init<V0, P0, V1, P1, V2, P2, V3, P3>(_ k0: KeyPath<Intent, P0>, _ k1: KeyPath<Intent, P1>, _ k2: KeyPath<Intent, P2>, _ k3: KeyPath<Intent, P3>)
    where V0: _IntentValue & Sendable, P0: IntentParameter<V0>, V1: _IntentValue & Sendable, P1: IntentParameter<V1>, V2: _IntentValue & Sendable, P2: IntentParameter<V2>, V3: _IntentValue & Sendable, P3: IntentParameter<V3> {
        self.init(keyPaths: [k0, k1, k2, k3])
    }

    public convenience init<V0, P0, V1, P1, V2, P2, V3, P3, V4, P4>(_ k0: KeyPath<Intent, P0>, _ k1: KeyPath<Intent, P1>, _ k2: KeyPath<Intent, P2>, _ k3: KeyPath<Intent, P3>, _ k4: KeyPath<Intent, P4>)
    where V0: _IntentValue & Sendable, P0: IntentParameter<V0>, V1: _IntentValue & Sendable, P1: IntentParameter<V1>, V2: _IntentValue & Sendable, P2: IntentParameter<V2>, V3: _IntentValue & Sendable, P3: IntentParameter<V3>, V4: _IntentValue & Sendable, P4: IntentParameter<V4> {
        self.init(keyPaths: [k0, k1, k2, k3, k4])
    }

    public convenience init<V0, P0, V1, P1, V2, P2, V3, P3, V4, P4, V5, P5>(_ k0: KeyPath<Intent, P0>, _ k1: KeyPath<Intent, P1>, _ k2: KeyPath<Intent, P2>, _ k3: KeyPath<Intent, P3>, _ k4: KeyPath<Intent, P4>, _ k5: KeyPath<Intent, P5>)
    where V0: _IntentValue & Sendable, P0: IntentParameter<V0>, V1: _IntentValue & Sendable, P1: IntentParameter<V1>, V2: _IntentValue & Sendable, P2: IntentParameter<V2>, V3: _IntentValue & Sendable, P3: IntentParameter<V3>, V4: _IntentValue & Sendable, P4: IntentParameter<V4>, V5: _IntentValue & Sendable, P5: IntentParameter<V5> {
        self.init(keyPaths: [k0, k1, k2, k3, k4, k5])
    }

    public convenience init<V0, P0, V1, P1, V2, P2, V3, P3, V4, P4, V5, P5, V6, P6>(_ k0: KeyPath<Intent, P0>, _ k1: KeyPath<Intent, P1>, _ k2: KeyPath<Intent, P2>, _ k3: KeyPath<Intent, P3>, _ k4: KeyPath<Intent, P4>, _ k5: KeyPath<Intent, P5>, _ k6: KeyPath<Intent, P6>)
    where V0: _IntentValue & Sendable, P0: IntentParameter<V0>, V1: _IntentValue & Sendable, P1: IntentParameter<V1>, V2: _IntentValue & Sendable, P2: IntentParameter<V2>, V3: _IntentValue & Sendable, P3: IntentParameter<V3>, V4: _IntentValue & Sendable, P4: IntentParameter<V4>, V5: _IntentValue & Sendable, P5: IntentParameter<V5>, V6: _IntentValue & Sendable, P6: IntentParameter<V6> {
        self.init(keyPaths: [k0, k1, k2, k3, k4, k5, k6])
    }

    public convenience init<V0, P0, V1, P1, V2, P2, V3, P3, V4, P4, V5, P5, V6, P6, V7, P7>(_ k0: KeyPath<Intent, P0>, _ k1: KeyPath<Intent, P1>, _ k2: KeyPath<Intent, P2>, _ k3: KeyPath<Intent, P3>, _ k4: KeyPath<Intent, P4>, _ k5: KeyPath<Intent, P5>, _ k6: KeyPath<Intent, P6>, _ k7: KeyPath<Intent, P7>)
    where V0: _IntentValue & Sendable, P0: IntentParameter<V0>, V1: _IntentValue & Sendable, P1: IntentParameter<V1>, V2: _IntentValue & Sendable, P2: IntentParameter<V2>, V3: _IntentValue & Sendable, P3: IntentParameter<V3>, V4: _IntentValue & Sendable, P4: IntentParameter<V4>, V5: _IntentValue & Sendable, P5: IntentParameter<V5>, V6: _IntentValue & Sendable, P6: IntentParameter<V6>, V7: _IntentValue & Sendable, P7: IntentParameter<V7> {
        self.init(keyPaths: [k0, k1, k2, k3, k4, k5, k6, k7])
    }

    public convenience init<V0, P0, V1, P1, V2, P2, V3, P3, V4, P4, V5, P5, V6, P6, V7, P7, V8, P8>(_ k0: KeyPath<Intent, P0>, _ k1: KeyPath<Intent, P1>, _ k2: KeyPath<Intent, P2>, _ k3: KeyPath<Intent, P3>, _ k4: KeyPath<Intent, P4>, _ k5: KeyPath<Intent, P5>, _ k6: KeyPath<Intent, P6>, _ k7: KeyPath<Intent, P7>, _ k8: KeyPath<Intent, P8>)
    where V0: _IntentValue & Sendable, P0: IntentParameter<V0>, V1: _IntentValue & Sendable, P1: IntentParameter<V1>, V2: _IntentValue & Sendable, P2: IntentParameter<V2>, V3: _IntentValue & Sendable, P3: IntentParameter<V3>, V4: _IntentValue & Sendable, P4: IntentParameter<V4>, V5: _IntentValue & Sendable, P5: IntentParameter<V5>, V6: _IntentValue & Sendable, P6: IntentParameter<V6>, V7: _IntentValue & Sendable, P7: IntentParameter<V7>, V8: _IntentValue & Sendable, P8: IntentParameter<V8> {
        self.init(keyPaths: [k0, k1, k2, k3, k4, k5, k6, k7, k8])
    }

    public convenience init<V0, P0, V1, P1, V2, P2, V3, P3, V4, P4, V5, P5, V6, P6, V7, P7, V8, P8, V9, P9>(_ k0: KeyPath<Intent, P0>, _ k1: KeyPath<Intent, P1>, _ k2: KeyPath<Intent, P2>, _ k3: KeyPath<Intent, P3>, _ k4: KeyPath<Intent, P4>, _ k5: KeyPath<Intent, P5>, _ k6: KeyPath<Intent, P6>, _ k7: KeyPath<Intent, P7>, _ k8: KeyPath<Intent, P8>, _ k9: KeyPath<Intent, P9>)
    where V0: _IntentValue & Sendable, P0: IntentParameter<V0>, V1: _IntentValue & Sendable, P1: IntentParameter<V1>, V2: _IntentValue & Sendable, P2: IntentParameter<V2>, V3: _IntentValue & Sendable, P3: IntentParameter<V3>, V4: _IntentValue & Sendable, P4: IntentParameter<V4>, V5: _IntentValue & Sendable, P5: IntentParameter<V5>, V6: _IntentValue & Sendable, P6: IntentParameter<V6>, V7: _IntentValue & Sendable, P7: IntentParameter<V7>, V8: _IntentValue & Sendable, P8: IntentParameter<V8>, V9: _IntentValue & Sendable, P9: IntentParameter<V9> {
        self.init(keyPaths: [k0, k1, k2, k3, k4, k5, k6, k7, k8, k9])
    }

    public convenience init<V0, P0, V1, P1, V2, P2, V3, P3, V4, P4, V5, P5, V6, P6, V7, P7, V8, P8, V9, P9, V10, P10>(_ k0: KeyPath<Intent, P0>, _ k1: KeyPath<Intent, P1>, _ k2: KeyPath<Intent, P2>, _ k3: KeyPath<Intent, P3>, _ k4: KeyPath<Intent, P4>, _ k5: KeyPath<Intent, P5>, _ k6: KeyPath<Intent, P6>, _ k7: KeyPath<Intent, P7>, _ k8: KeyPath<Intent, P8>, _ k9: KeyPath<Intent, P9>, _ k10: KeyPath<Intent, P10>)
    where V0: _IntentValue & Sendable, P0: IntentParameter<V0>, V1: _IntentValue & Sendable, P1: IntentParameter<V1>, V2: _IntentValue & Sendable, P2: IntentParameter<V2>, V3: _IntentValue & Sendable, P3: IntentParameter<V3>, V4: _IntentValue & Sendable, P4: IntentParameter<V4>, V5: _IntentValue & Sendable, P5: IntentParameter<V5>, V6: _IntentValue & Sendable, P6: IntentParameter<V6>, V7: _IntentValue & Sendable, P7: IntentParameter<V7>, V8: _IntentValue & Sendable, P8: IntentParameter<V8>, V9: _IntentValue & Sendable, P9: IntentParameter<V9>, V10: _IntentValue & Sendable, P10: IntentParameter<V10> {
        self.init(keyPaths: [k0, k1, k2, k3, k4, k5, k6, k7, k8, k9, k10])
    }

    public convenience init<V0, P0, V1, P1, V2, P2, V3, P3, V4, P4, V5, P5, V6, P6, V7, P7, V8, P8, V9, P9, V10, P10, V11, P11>(_ k0: KeyPath<Intent, P0>, _ k1: KeyPath<Intent, P1>, _ k2: KeyPath<Intent, P2>, _ k3: KeyPath<Intent, P3>, _ k4: KeyPath<Intent, P4>, _ k5: KeyPath<Intent, P5>, _ k6: KeyPath<Intent, P6>, _ k7: KeyPath<Intent, P7>, _ k8: KeyPath<Intent, P8>, _ k9: KeyPath<Intent, P9>, _ k10: KeyPath<Intent, P10>, _ k11: KeyPath<Intent, P11>)
    where V0: _IntentValue & Sendable, P0: IntentParameter<V0>, V1: _IntentValue & Sendable, P1: IntentParameter<V1>, V2: _IntentValue & Sendable, P2: IntentParameter<V2>, V3: _IntentValue & Sendable, P3: IntentParameter<V3>, V4: _IntentValue & Sendable, P4: IntentParameter<V4>, V5: _IntentValue & Sendable, P5: IntentParameter<V5>, V6: _IntentValue & Sendable, P6: IntentParameter<V6>, V7: _IntentValue & Sendable, P7: IntentParameter<V7>, V8: _IntentValue & Sendable, P8: IntentParameter<V8>, V9: _IntentValue & Sendable, P9: IntentParameter<V9>, V10: _IntentValue & Sendable, P10: IntentParameter<V10>, V11: _IntentValue & Sendable, P11: IntentParameter<V11> {
        self.init(keyPaths: [k0, k1, k2, k3, k4, k5, k6, k7, k8, k9, k10, k11])
    }

    public convenience init<V0, P0, V1, P1, V2, P2, V3, P3, V4, P4, V5, P5, V6, P6, V7, P7, V8, P8, V9, P9, V10, P10, V11, P11, V12, P12>(_ k0: KeyPath<Intent, P0>, _ k1: KeyPath<Intent, P1>, _ k2: KeyPath<Intent, P2>, _ k3: KeyPath<Intent, P3>, _ k4: KeyPath<Intent, P4>, _ k5: KeyPath<Intent, P5>, _ k6: KeyPath<Intent, P6>, _ k7: KeyPath<Intent, P7>, _ k8: KeyPath<Intent, P8>, _ k9: KeyPath<Intent, P9>, _ k10: KeyPath<Intent, P10>, _ k11: KeyPath<Intent, P11>, _ k12: KeyPath<Intent, P12>)
    where V0: _IntentValue & Sendable, P0: IntentParameter<V0>, V1: _IntentValue & Sendable, P1: IntentParameter<V1>, V2: _IntentValue & Sendable, P2: IntentParameter<V2>, V3: _IntentValue & Sendable, P3: IntentParameter<V3>, V4: _IntentValue & Sendable, P4: IntentParameter<V4>, V5: _IntentValue & Sendable, P5: IntentParameter<V5>, V6: _IntentValue & Sendable, P6: IntentParameter<V6>, V7: _IntentValue & Sendable, P7: IntentParameter<V7>, V8: _IntentValue & Sendable, P8: IntentParameter<V8>, V9: _IntentValue & Sendable, P9: IntentParameter<V9>, V10: _IntentValue & Sendable, P10: IntentParameter<V10>, V11: _IntentValue & Sendable, P11: IntentParameter<V11>, V12: _IntentValue & Sendable, P12: IntentParameter<V12> {
        self.init(keyPaths: [k0, k1, k2, k3, k4, k5, k6, k7, k8, k9, k10, k11, k12])
    }

    public convenience init<V0, P0, V1, P1, V2, P2, V3, P3, V4, P4, V5, P5, V6, P6, V7, P7, V8, P8, V9, P9, V10, P10, V11, P11, V12, P12, V13, P13>(_ k0: KeyPath<Intent, P0>, _ k1: KeyPath<Intent, P1>, _ k2: KeyPath<Intent, P2>, _ k3: KeyPath<Intent, P3>, _ k4: KeyPath<Intent, P4>, _ k5: KeyPath<Intent, P5>, _ k6: KeyPath<Intent, P6>, _ k7: KeyPath<Intent, P7>, _ k8: KeyPath<Intent, P8>, _ k9: KeyPath<Intent, P9>, _ k10: KeyPath<Intent, P10>, _ k11: KeyPath<Intent, P11>, _ k12: KeyPath<Intent, P12>, _ k13: KeyPath<Intent, P13>)
    where V0: _IntentValue & Sendable, P0: IntentParameter<V0>, V1: _IntentValue & Sendable, P1: IntentParameter<V1>, V2: _IntentValue & Sendable, P2: IntentParameter<V2>, V3: _IntentValue & Sendable, P3: IntentParameter<V3>, V4: _IntentValue & Sendable, P4: IntentParameter<V4>, V5: _IntentValue & Sendable, P5: IntentParameter<V5>, V6: _IntentValue & Sendable, P6: IntentParameter<V6>, V7: _IntentValue & Sendable, P7: IntentParameter<V7>, V8: _IntentValue & Sendable, P8: IntentParameter<V8>, V9: _IntentValue & Sendable, P9: IntentParameter<V9>, V10: _IntentValue & Sendable, P10: IntentParameter<V10>, V11: _IntentValue & Sendable, P11: IntentParameter<V11>, V12: _IntentValue & Sendable, P12: IntentParameter<V12>, V13: _IntentValue & Sendable, P13: IntentParameter<V13> {
        self.init(keyPaths: [k0, k1, k2, k3, k4, k5, k6, k7, k8, k9, k10, k11, k12, k13])
    }

    public convenience init<V0, P0, V1, P1, V2, P2, V3, P3, V4, P4, V5, P5, V6, P6, V7, P7, V8, P8, V9, P9, V10, P10, V11, P11, V12, P12, V13, P13, V14, P14>(_ k0: KeyPath<Intent, P0>, _ k1: KeyPath<Intent, P1>, _ k2: KeyPath<Intent, P2>, _ k3: KeyPath<Intent, P3>, _ k4: KeyPath<Intent, P4>, _ k5: KeyPath<Intent, P5>, _ k6: KeyPath<Intent, P6>, _ k7: KeyPath<Intent, P7>, _ k8: KeyPath<Intent, P8>, _ k9: KeyPath<Intent, P9>, _ k10: KeyPath<Intent, P10>, _ k11: KeyPath<Intent, P11>, _ k12: KeyPath<Intent, P12>, _ k13: KeyPath<Intent, P13>, _ k14: KeyPath<Intent, P14>)
    where V0: _IntentValue & Sendable, P0: IntentParameter<V0>, V1: _IntentValue & Sendable, P1: IntentParameter<V1>, V2: _IntentValue & Sendable, P2: IntentParameter<V2>, V3: _IntentValue & Sendable, P3: IntentParameter<V3>, V4: _IntentValue & Sendable, P4: IntentParameter<V4>, V5: _IntentValue & Sendable, P5: IntentParameter<V5>, V6: _IntentValue & Sendable, P6: IntentParameter<V6>, V7: _IntentValue & Sendable, P7: IntentParameter<V7>, V8: _IntentValue & Sendable, P8: IntentParameter<V8>, V9: _IntentValue & Sendable, P9: IntentParameter<V9>, V10: _IntentValue & Sendable, P10: IntentParameter<V10>, V11: _IntentValue & Sendable, P11: IntentParameter<V11>, V12: _IntentValue & Sendable, P12: IntentParameter<V12>, V13: _IntentValue & Sendable, P13: IntentParameter<V13>, V14: _IntentValue & Sendable, P14: IntentParameter<V14> {
        self.init(keyPaths: [k0, k1, k2, k3, k4, k5, k6, k7, k8, k9, k10, k11, k12, k13, k14])
    }
}

extension String: _IntentValue {
    public typealias ValueType = String
    public typealias UnwrappedType = String
    public typealias Specification = EmptyResolverSpecification<String>
    public static var defaultResolverSpecification: EmptyResolverSpecification<String> { EmptyResolverSpecification() }
}

extension Int: _IntentValue {
    public typealias ValueType = Int
    public typealias UnwrappedType = Int
    public typealias Specification = EmptyResolverSpecification<Int>
    public static var defaultResolverSpecification: EmptyResolverSpecification<Int> { EmptyResolverSpecification() }
}

extension Double: _IntentValue {
    public typealias ValueType = Double
    public typealias UnwrappedType = Double
    public typealias Specification = EmptyResolverSpecification<Double>
    public static var defaultResolverSpecification: EmptyResolverSpecification<Double> { EmptyResolverSpecification() }
}

extension Bool: _IntentValue {
    public typealias ValueType = Bool
    public typealias UnwrappedType = Bool
    public typealias Specification = EmptyResolverSpecification<Bool>
    public static var defaultResolverSpecification: EmptyResolverSpecification<Bool> { EmptyResolverSpecification() }
}

extension Date: _IntentValue {
    public typealias ValueType = Date
    public typealias UnwrappedType = Date
    public typealias Specification = EmptyResolverSpecification<Date>
    public static var defaultResolverSpecification: EmptyResolverSpecification<Date> { EmptyResolverSpecification() }
}

extension DateComponents: _IntentValue {
    public typealias ValueType = DateComponents
    public typealias UnwrappedType = DateComponents
    public typealias Specification = EmptyResolverSpecification<DateComponents>
    public static var defaultResolverSpecification: EmptyResolverSpecification<DateComponents> { EmptyResolverSpecification() }
}

extension URL: _IntentValue {
    public typealias ValueType = URL
    public typealias UnwrappedType = URL
    public typealias Specification = EmptyResolverSpecification<URL>
    public static var defaultResolverSpecification: EmptyResolverSpecification<URL> { EmptyResolverSpecification() }
}

extension AttributedString: _IntentValue {
    public typealias ValueType = AttributedString
    public typealias UnwrappedType = AttributedString
    public typealias Specification = EmptyResolverSpecification<AttributedString>
    public static var defaultResolverSpecification: EmptyResolverSpecification<AttributedString> { EmptyResolverSpecification() }
}

extension Swift.Duration: _IntentValue {
    public typealias ValueType = Swift.Duration
    public typealias UnwrappedType = Swift.Duration
    public typealias Specification = EmptyResolverSpecification<Swift.Duration>
    public static var defaultResolverSpecification: EmptyResolverSpecification<Swift.Duration> { EmptyResolverSpecification() }
}

extension Calendar.RecurrenceRule: _IntentValue {
    public typealias ValueType = Calendar.RecurrenceRule
    public typealias UnwrappedType = Calendar.RecurrenceRule
    public typealias Specification = EmptyResolverSpecification<Calendar.RecurrenceRule>
    public static var defaultResolverSpecification: EmptyResolverSpecification<Calendar.RecurrenceRule> { EmptyResolverSpecification() }
}

extension IntentFile {
    public typealias ValueType = IntentFile
    public typealias UnwrappedType = IntentFile
    public typealias Specification = EmptyResolverSpecification<IntentFile>
    public static var defaultResolverSpecification: EmptyResolverSpecification<IntentFile> { EmptyResolverSpecification() }
}

extension IntentPerson {
    public typealias ValueType = IntentPerson
    public typealias UnwrappedType = IntentPerson
    public typealias Specification = EmptyResolverSpecification<IntentPerson>
    public static var defaultResolverSpecification: EmptyResolverSpecification<IntentPerson> { EmptyResolverSpecification() }
}

extension IntentPaymentMethod {
    public typealias ValueType = IntentPaymentMethod
    public typealias UnwrappedType = IntentPaymentMethod
    public typealias Specification = EmptyResolverSpecification<IntentPaymentMethod>
    public static var defaultResolverSpecification: EmptyResolverSpecification<IntentPaymentMethod> { EmptyResolverSpecification() }
}

extension IntentCurrencyAmount {
    public typealias ValueType = IntentCurrencyAmount
    public typealias UnwrappedType = IntentCurrencyAmount
    public typealias Specification = EmptyResolverSpecification<IntentCurrencyAmount>
    public static var defaultResolverSpecification: EmptyResolverSpecification<IntentCurrencyAmount> { EmptyResolverSpecification() }
}

extension StringSearchCriteria {
    public typealias ValueType = StringSearchCriteria
    public typealias UnwrappedType = StringSearchCriteria
    public typealias Specification = EmptyResolverSpecification<StringSearchCriteria>
    public static var defaultResolverSpecification: EmptyResolverSpecification<StringSearchCriteria> { EmptyResolverSpecification() }
}

extension CLPlacemark: _IntentValue {
    public typealias ValueType = CLPlacemark
    public typealias UnwrappedType = CLPlacemark
    public typealias Specification = EmptyResolverSpecification<CLPlacemark>
    public static var defaultResolverSpecification: EmptyResolverSpecification<CLPlacemark> { EmptyResolverSpecification() }
}

extension EntityIdentifier: _IntentValue {
    public typealias ValueType = EntityIdentifier
    public typealias UnwrappedType = EntityIdentifier
    public typealias Specification = EmptyResolverSpecification<EntityIdentifier>
    public static var defaultResolverSpecification: EmptyResolverSpecification<EntityIdentifier> { EmptyResolverSpecification() }
}

extension EntityCollection {
    public typealias Specification = EmptyResolverSpecification<EntityCollection<Entity>>
    public static var defaultResolverSpecification: EmptyResolverSpecification<EntityCollection<Entity>> { EmptyResolverSpecification() }
}

extension EntityCollectionSearchCriteria {
    public typealias Specification = EmptyResolverSpecification<EntityCollectionSearchCriteria<Entity>>
    public static var defaultResolverSpecification: EmptyResolverSpecification<EntityCollectionSearchCriteria<Entity>> { EmptyResolverSpecification() }
}

extension EntityCollectionSearchCriteria {
    public typealias ValueType = EntityCollectionSearchCriteria<Entity>
    public typealias UnwrappedType = EntityCollectionSearchCriteria<Entity>
}

extension AppEntity where Specification == EmptyResolverSpecification<Self> {
    public static var defaultResolverSpecification: EmptyResolverSpecification<Self> { EmptyResolverSpecification() }
}

extension AppEnum where Specification == EmptyResolverSpecification<Self> {
    public static var defaultResolverSpecification: EmptyResolverSpecification<Self> { EmptyResolverSpecification() }
}
