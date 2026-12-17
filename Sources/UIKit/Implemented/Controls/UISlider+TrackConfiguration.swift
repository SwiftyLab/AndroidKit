import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import FoundationNetworking
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

// A slider's track configuration. Positions (ticks, the neutral value, the enabled range) are fractions of
// the track, 0 at the minimum value and 1 at the maximum, as on iOS.

extension UISlider {
    public struct TrackConfiguration: Hashable, Equatable {
        private var _allowsTickValuesOnly: Bool
        private var _neutralValue: Float
        private var _enabledRange: ClosedRange<Float>
        private var _ticks: [UISlider.TrackConfiguration.Tick]

        /// `numberOfTicks` evenly spaced ticks, at both ends and between.
        public init(allowsTickValuesOnly: Bool = true, neutralValue: Float = 0, enabledRange: ClosedRange<Float> = 0...1, numberOfTicks: Int) {
            let n = max(0, numberOfTicks)
            let ticks = (0..<n).map { Tick(position: n == 1 ? 0 : Float($0) / Float(n - 1)) }
            self.init(allowsTickValuesOnly: allowsTickValuesOnly, neutralValue: neutralValue, enabledRange: enabledRange, ticks: ticks)
        }

        public init(allowsTickValuesOnly: Bool = true, neutralValue: Float = 0, enabledRange: ClosedRange<Float> = 0...1, ticks: [UISlider.TrackConfiguration.Tick]) {
            _allowsTickValuesOnly = allowsTickValuesOnly
            _neutralValue = min(1, max(0, neutralValue))
            _enabledRange = max(0, enabledRange.lowerBound)...min(1, max(max(0, enabledRange.lowerBound), enabledRange.upperBound))
            _ticks = ticks.sorted { $0.position < $1.position }
        }

        /// Whether the thumb only rests on ticks (when there are any).
        public var allowsTickValuesOnly: Bool { _allowsTickValuesOnly }
        /// Where the fill starts: the track fills from here to the thumb, on either side.
        public var neutralValue: Float { _neutralValue }
        /// The part of the track the thumb can move in.
        public var enabledRange: ClosedRange<Float> { _enabledRange }
        public var ticks: [UISlider.TrackConfiguration.Tick] { _ticks }
    }
}

extension UISlider.TrackConfiguration {
    /// A mark on the track, drawn as a dot or as its image. The title is kept but not drawn.
    public struct Tick: Hashable, Equatable {
        private var _position: Float
        private var _title: String?
        private var _image: UIImage?

        public init(position: Float, title: String? = nil, image: UIImage? = nil) {
            _position = min(1, max(0, position))
            _title = title
            _image = image
        }

        public var position: Float { _position }
        public var title: String? { _title }
        public var image: UIImage? { _image }

        public static func == (a: Self, b: Self) -> Bool { a._position == b._position && a._title == b._title && a._image === b._image }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(_position)
            hasher.combine(_title)
            hasher.combine(_image.map(ObjectIdentifier.init))
        }
    }
}

/// A tick on the track.
final class _UISliderTickView: UIImageView {}

extension UISlider {
    func _trackConfigurationChanged() {
        if trackConfiguration != nil {
            let constrained = _constrainedByTrackConfiguration(value)
            if constrained != value { setValue(constrained, animated: false) }
        }
        _AccessibilityTree.setNeedsUpdate()
        setNeedsLayout()
    }

    private func _fraction(of value: Float) -> Float {
        let range = maximumValue - minimumValue
        return range > 0 ? (value - minimumValue) / range : 0
    }

    private func _value(atFraction f: Float) -> Float { minimumValue + f * (maximumValue - minimumValue) }

    /// A value the user moved to, kept in the enabled range and on a tick when only ticks are allowed.
    func _constrainedByTrackConfiguration(_ value: Float) -> Float {
        guard let config = trackConfiguration else { return value }
        var f = min(config.enabledRange.upperBound, max(config.enabledRange.lowerBound, _fraction(of: value)))
        if config.allowsTickValuesOnly {
            let allowed = config.ticks.map(\.position).filter { config.enabledRange.contains($0) }
            if let nearest = allowed.min(by: { abs($0 - f) < abs($1 - f) }) { f = nearest }
        }
        return _value(atFraction: f)
    }

    /// The tick the value sits on, if any.
    var _currentTick: TrackConfiguration.Tick? {
        guard let config = trackConfiguration else { return nil }
        let f = _fraction(of: value)
        return config.ticks.first { abs($0.position - f) < 0.0005 }
    }

    /// With a configuration: the fill runs between the neutral value and the thumb (where `fills`: otherwise it's already
    /// laid out), and the ticks sit on the track below the thumb.
    func _layoutTrackConfiguration(track: CGRect, thumb: CGRect, minimumTrack: UIView, maximumTrack: UIView, thumbView: UIView, hasGap: Bool, fills: Bool) {
        let existing = subviews.compactMap { $0 as? _UISliderTickView }
        guard let config = trackConfiguration else {
            for t in existing { t.removeFromSuperview() }
            return
        }
        let rtl = effectiveUserInterfaceLayoutDirection == .rightToLeft
        let traits = traitCollection, style = traits.theme._control(\.slider), state = _styleState
        func x(_ f: Float) -> CGFloat {
            let inset = thumbView.isHidden ? 0 : thumb.width / 2
            let usable = max(0, track.width - 2 * inset)
            let along = inset + CGFloat(f) * usable
            return rtl ? track.maxX - along : track.minX + along
        }
        if fills {
            let neutral = x(config.neutralValue)
            let at = thumbView.isHidden ? x(_fraction(of: value)) : thumb.midX
            maximumTrack.frame = track
            minimumTrack.frame = CGRect(x: min(neutral, at), y: track.minY, width: abs(at - neutral), height: track.height)
        }
        var views = existing
        while views.count < config.ticks.count {
            let v = _UISliderTickView()
            v.isUserInteractionEnabled = false
            v.contentMode = .scaleAspectFit
            insertSubview(v, belowSubview: thumbView)
            views.append(v)
        }
        while views.count > config.ticks.count { views.removeLast().removeFromSuperview() }
        let filledRange = minimumTrack.frame
        for (tick, v) in zip(config.ticks, views) {
            var cx = x(tick.position)
            let filled = !minimumTrack.isHidden && cx >= filledRange.minX && cx <= filledRange.maxX && filledRange.width > 0
            v.isHidden = false
            if hasGap {
                // Within the track's round ends, and not in the gaps at the thumb and the neutral value.
                cx = _clamp(cx, track.minX + track.height / 2, track.maxX - track.height / 2)
                let reach = thumb.width / 2 + style.thumbGap + style.tickSize / 2, along = CGFloat(config.neutralValue) * track.width
                v.isHidden = !thumbView.isHidden && (abs(cx - thumb.midX) <= reach
                    || along > 0 && abs(cx - (rtl ? track.maxX - along : track.minX + along)) <= reach)
            }
            if let image = tick.image {
                v.image = image.renderingMode == .alwaysOriginal ? image : image.withRenderingMode(.alwaysTemplate)
                v.backgroundColor = nil
                v.layer.cornerRadius = 0
                v.tintColor = UIColor.secondaryLabel.resolvedColor(with: traits)
                v.frame = CGRect(x: cx - 5, y: track.midY - 5, width: 10, height: 10)
            } else {
                let d = style.tickSize
                v.image = nil
                v.backgroundColor = (filled ? style.minimumTick : style.maximumTick).resolved(state, with: traits)
                v.layer.cornerRadius = d / 2
                v.frame = CGRect(x: cx - d / 2, y: track.midY - d / 2, width: d, height: d)
            }
            v.alpha = config.enabledRange.contains(tick.position) ? 1 : 0.4
        }
    }
}
