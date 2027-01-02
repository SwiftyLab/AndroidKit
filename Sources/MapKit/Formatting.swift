// Map geometry helpers and the distance formatter. Pure Swift.

import Foundation
import CoreLocation
import CoreGraphics

// MARK: - Geometry helpers

public func MKMapPointEqualToPoint(_ point1: MKMapPoint, _ point2: MKMapPoint) -> Bool {
    point1.x == point2.x && point1.y == point2.y
}

public func MKMapSizeEqualToSize(_ size1: MKMapSize, _ size2: MKMapSize) -> Bool { size1 == size2 }

public func MKMapRectEqualToRect(_ rect1: MKMapRect, _ rect2: MKMapRect) -> Bool { rect1 == rect2 }

/// Writes the slice `amount` deep from `edge` and what's left of the rect.
public func MKMapRectDivide(_ rect: MKMapRect, _ slice: UnsafeMutablePointer<MKMapRect>,
                            _ remainder: UnsafeMutablePointer<MKMapRect>, _ amount: Double, _ edge: CGRectEdge) {
    let parts = rect.divided(at: amount, from: edge)
    slice.pointee = parts.slice
    remainder.pointee = parts.remainder
}

/// `{x, y}`.
public func MKStringFromMapPoint(_ point: MKMapPoint) -> String { "{\(_mkNumber(point.x)), \(_mkNumber(point.y))}" }

/// `{width, height}`.
public func MKStringFromMapSize(_ size: MKMapSize) -> String { "{\(_mkNumber(size.width)), \(_mkNumber(size.height))}" }

/// `{{x, y}, {width, height}}`.
public func MKStringFromMapRect(_ rect: MKMapRect) -> String {
    "{\(MKStringFromMapPoint(rect.origin)), \(MKStringFromMapSize(rect.size))}"
}

private func _mkNumber(_ value: Double) -> String {
    value.rounded() == value && abs(value) < 1e15 ? String(Int64(value)) : String(value)
}

/// How wide, in map points, to draw a road at a zoom scale: about 12 m of ground at the equator, and never
/// thinner than two screen points.
public func MKRoadWidthAtZoomScale(_ zoomScale: MKZoomScale) -> CGFloat {
    let ground = 12 * MKMapPointsPerMeterAtLatitude(0)
    return CGFloat(max(ground, 2 / max(Double(zoomScale), .leastNonzeroMagnitude)))
}

// MARK: - Distance formatter

/// Turns a distance in meters into text such as "350 m", "1.2 km", "500 ft" or "3 mi", and back. The units
/// follow the locale unless `units` picks them.
open class MKDistanceFormatter: Formatter, @unchecked Sendable {
    public enum Units: UInt, @unchecked Sendable {
        case `default` = 0
        case metric = 1
        case imperial = 2
        case imperialWithYards = 3
    }

    public enum DistanceUnitStyle: UInt, @unchecked Sendable {
        case `default` = 0
        case abbreviated = 1
        case full = 2
    }

    private var _locale: Locale?
    open var locale: Locale! {
        get { _locale ?? .current }
        set { _locale = newValue }
    }
    open var units: Units = .default
    open var unitStyle: DistanceUnitStyle = .default

    public override init() { super.init() }
    public required init?(coder: NSCoder) { super.init(coder: coder) }

    /// The units the formatter uses, with `.default` resolved from the locale.
    var _resolvedUnits: Units {
        guard units == .default else { return units }
        let locale = self.locale ?? .current
        if locale.usesMetricSystem { return .metric }
        return locale.region?.identifier == "GB" ? .imperialWithYards : .imperial
    }

    var _usesMetric: Bool { _resolvedUnits == .metric }

    private func _name(_ symbol: String, _ singular: String, _ plural: String, count: Double) -> String {
        switch unitStyle {
        case .full: return count == 1 ? singular : plural
        default: return symbol
        }
    }

    private func _number(_ value: Double, fractionDigits: Int) -> String {
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = fractionDigits
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }

    open func string(fromDistance distance: CLLocationDistance) -> String {
        guard distance.isFinite else { return "" }
        let meters = abs(distance)
        switch _resolvedUnits {
        case .metric, .default:
            if meters < 1000 {
                let rounded = meters < 100 ? meters.rounded() : (meters / 10).rounded() * 10
                return "\(_number(rounded, fractionDigits: 0)) \(_name("m", "meter", "meters", count: rounded))"
            }
            let km = meters / 1000
            let rounded = km < 10 ? (km * 10).rounded() / 10 : km.rounded()
            return "\(_number(rounded, fractionDigits: 1)) \(_name("km", "kilometer", "kilometers", count: rounded))"
        case .imperial, .imperialWithYards:
            let miles = meters / 1609.344
            if miles < 0.1 {
                if _resolvedUnits == .imperialWithYards {
                    let yards = (meters / 0.9144).rounded()
                    return "\(_number(yards, fractionDigits: 0)) \(_name("yd", "yard", "yards", count: yards))"
                }
                let feet = meters / 0.3048
                let rounded = feet < 100 ? feet.rounded() : (feet / 10).rounded() * 10
                return "\(_number(rounded, fractionDigits: 0)) \(_name("ft", "foot", "feet", count: rounded))"
            }
            let rounded = miles < 10 ? (miles * 10).rounded() / 10 : miles.rounded()
            return "\(_number(rounded, fractionDigits: 1)) \(_name("mi", "mile", "miles", count: rounded))"
        }
    }

    /// Reads text such as "1.5 km" or "300 feet"; a bare number is taken in the formatter's small unit (meters,
    /// or feet or yards). Unreadable text gives 0.
    open func distance(from distance: String) -> CLLocationDistance {
        let text = distance.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let numberEnd = text.firstIndex { !($0.isNumber || $0 == "." || $0 == "," || $0 == "-") } ?? text.endIndex
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        let numberText = String(text[..<numberEnd])
        guard let value = formatter.number(from: numberText)?.doubleValue ?? Double(numberText.replacingOccurrences(of: ",", with: "")) else {
            return 0
        }
        let unit = text[numberEnd...].trimmingCharacters(in: .whitespaces)
        let factors: [(names: [String], meters: Double)] = [
            (["km", "kilometer", "kilometers", "kilometre", "kilometres"], 1000),
            (["m", "meter", "meters", "metre", "metres"], 1),
            (["mi", "mile", "miles"], 1609.344),
            (["yd", "yard", "yards"], 0.9144),
            (["ft", "foot", "feet"], 0.3048),
        ]
        if unit.isEmpty {
            switch _resolvedUnits {
            case .metric, .default: return value
            case .imperial: return value * 0.3048
            case .imperialWithYards: return value * 0.9144
            }
        }
        return factors.first { $0.names.contains(unit) }.map { value * $0.meters } ?? 0
    }

    open override func string(for obj: Any?) -> String? {
        if let number = obj as? NSNumber { return string(fromDistance: number.doubleValue) }
        if let value = obj as? Double { return string(fromDistance: value) }
        return nil
    }
}
