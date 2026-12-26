import Foundation
import Testing
import UIKitPlatform
@testable import UIKit

/// A window holding `control` at `frame`, and a touch driver for it.
@MainActor private func host(_ control: UIView, at frame: CGRect) -> (UIWindow, ScrollTouchDriver) {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
    window.isHidden = false
    control.frame = frame
    window.addSubview(control)
    window.layoutIfNeeded()
    return (window, ScrollTouchDriver(window: window))
}

/// A blank square image `side` points across.
@MainActor private func _testImage(_ side: CGFloat) -> UIImage {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in }
}

/// Counts the events a control sends.
@MainActor private final class EventLog {
    var events: [String] = []
    init(_ control: UIControl, _ list: [(String, UIControl.Event)] = [("valueChanged", .valueChanged), ("primary", .primaryActionTriggered), ("touchUpInside", .touchUpInside)]) {
        for (name, event) in list { control.addAction(UIAction { [weak self] _ in self?.events.append(name) }, for: event) }
    }
    func count(_ name: String) -> Int { events.filter { $0 == name }.count }
}

extension SharedStateTests {
@MainActor @Suite struct SwitchTests {
    @Test func defaultsAndSize() {
        let s = UISwitch(frame: CGRect(x: 10, y: 10, width: 200, height: 100))
        #expect(s.frame.size == CGSize(width: 51, height: 31))
        #expect(s.intrinsicContentSize == CGSize(width: 51, height: 31))
        #expect(!s.isOn)
        #expect(s.style == .sliding)
        #expect(s.accessibilityTraits.contains(.toggleButton))
        #expect(s.accessibilityValue == "0")
    }

    @Test func tapTogglesAndSendsValueChangedOnce() {
        let s = UISwitch()
        let (_, d) = host(s, at: CGRect(x: 100, y: 100, width: 51, height: 31))
        let log = EventLog(s)
        d.tap(CGPoint(x: 120, y: 115))
        #expect(s.isOn)
        #expect(log.count("valueChanged") == 1)
        #expect(log.count("primary") == 1)
        #expect(log.count("touchUpInside") == 1)
        #expect(s.accessibilityValue == "1")
        d.time += 1
        d.tap(CGPoint(x: 120, y: 115))
        #expect(!s.isOn)
        #expect(log.count("valueChanged") == 2)
    }

    @Test func settingInCodeSendsNothing() {
        let s = UISwitch()
        let log = EventLog(s)
        s.setOn(true, animated: true)
        s.isOn = false
        #expect(log.events.isEmpty)
    }

    @Test func dragKeepsTheSideTheFingerIsOn() {
        let s = UISwitch()
        let (_, d) = host(s, at: CGRect(x: 100, y: 100, width: 51, height: 31))
        let log = EventLog(s)
        // Dragging right turns it on; dragging back left before lifting leaves it off.
        d.drag(from: CGPoint(x: 110, y: 115), to: CGPoint(x: 145, y: 115))
        #expect(s.isOn)
        #expect(log.count("valueChanged") == 1)
        d.time += 1
        d.drag(from: CGPoint(x: 140, y: 115), to: CGPoint(x: 147, y: 115))
        #expect(s.isOn, "dragging to the side it's already on changes nothing")
        #expect(log.count("valueChanged") == 1)
    }

    @Test func disabledSwitchIgnoresTouches() {
        let s = UISwitch()
        let (_, d) = host(s, at: CGRect(x: 100, y: 100, width: 51, height: 31))
        s.isEnabled = false
        d.tap(CGPoint(x: 120, y: 115))
        #expect(!s.isOn)
        #expect(s.accessibilityTraits.contains(.notEnabled))
    }

    @Test func primaryActionFiresOnToggle() {
        var fired = 0
        let s = UISwitch(frame: .zero, primaryAction: UIAction { _ in fired += 1 })
        #expect(s.accessibilityActivate())
        #expect(s.isOn)
        #expect(fired == 1)
    }
}
}

extension SharedStateTests {
@MainActor @Suite struct SliderTests {
    @Test func valueIsClampedAndRangeAdjusts() {
        let s = UISlider()
        #expect(s.value == 0 && s.minimumValue == 0 && s.maximumValue == 1)
        s.value = 2
        #expect(s.value == 1)
        s.maximumValue = 10
        s.value = 5
        s.minimumValue = 6
        #expect(s.value == 6)
        s.maximumValue = 3
        #expect(s.minimumValue == 3 && s.value == 3)
        #expect(s.intrinsicContentSize.height == 31)
    }

    @Test func draggingTheThumbChangesTheValueContinuously() {
        let s = UISlider()
        let (_, d) = host(s, at: CGRect(x: 0, y: 100, width: 228, height: 31))
        let log = EventLog(s)
        // The thumb (28 wide) starts at x 0...28; its travel is 200 points.
        d.drag(from: CGPoint(x: 14, y: 115), to: CGPoint(x: 114, y: 115))
        #expect(abs(s.value - 0.5) < 0.01)
        #expect(log.count("valueChanged") >= 5)
        #expect(log.count("valueChanged") == log.count("primary"))
    }

    @Test func nonContinuousSliderSendsOnceAtTheEnd() {
        let s = UISlider()
        s.isContinuous = false
        let (_, d) = host(s, at: CGRect(x: 0, y: 100, width: 228, height: 31))
        let log = EventLog(s)
        d.drag(from: CGPoint(x: 14, y: 115), to: CGPoint(x: 214, y: 115))
        #expect(s.value == 1)
        #expect(log.count("valueChanged") == 1)
    }

    @Test func touchingTheTrackMovesTheThumbThere() {
        let s = UISlider()
        let (_, d) = host(s, at: CGRect(x: 0, y: 100, width: 228, height: 31))
        d.tap(CGPoint(x: 164, y: 115))
        #expect(abs(s.value - 0.75) < 0.01)
    }

    @Test func rectOverridesAreHonoured() {
        final class Inset: UISlider {
            override func trackRect(forBounds bounds: CGRect) -> CGRect { CGRect(x: 50, y: bounds.midY - 2, width: 100, height: 4) }
            override func thumbRect(forBounds bounds: CGRect, trackRect rect: CGRect, value: Float) -> CGRect {
                CGRect(x: rect.minX + CGFloat(value) * rect.width - 5, y: rect.midY - 5, width: 10, height: 10)
            }
        }
        let s = Inset()
        let (_, d) = host(s, at: CGRect(x: 0, y: 100, width: 300, height: 31))
        s.value = 0.5
        s.layoutIfNeeded()
        let thumb = s.subviews.first { $0.frame.size == CGSize(width: 10, height: 10) }
        #expect(thumb?.frame.midX == 100)
        // A touch at the far right of the view is outside the overridden track.
        d.tap(CGPoint(x: 290, y: 115))
        #expect(s.value == 0.5)
    }

    @Test func valueImagesNarrowTheTrack() {
        let s = UISlider()
        let image = _testImage(20)
        s.minimumValueImage = image
        s.maximumValueImage = image
        let track = s.trackRect(forBounds: CGRect(x: 0, y: 0, width: 300, height: 31))
        #expect(track.minX == 32 && track.maxX == 268)
        #expect(s.minimumValueImageRect(forBounds: CGRect(x: 0, y: 0, width: 300, height: 31)).width == 20)
    }

    @Test func perStateImagesFallBackToNormal() {
        let s = UISlider()
        let image = _testImage(30)
        s.setThumbImage(image, for: .normal)
        #expect(s.thumbImage(for: .normal) === image)
        #expect(s.thumbImage(for: .highlighted) == nil)
        s.isHighlighted = true
        #expect(s.currentThumbImage === image)
    }

    @Test func accessibilityAdjustsByATenth() {
        let s = UISlider()
        let log = EventLog(s)
        s.accessibilityIncrement()
        #expect(abs(s.value - 0.1) < 0.0001)
        #expect(log.count("valueChanged") == 1)
        #expect(s.accessibilityValue == "10%")
        #expect(s.accessibilityTraits.contains(.adjustable))
    }
}
}

extension SharedStateTests {
@MainActor @Suite struct StepperTests {
    @Test func defaults() {
        let s = UIStepper()
        #expect(s.value == 0 && s.minimumValue == 0 && s.maximumValue == 100 && s.stepValue == 1)
        #expect(s.isContinuous && s.autorepeat && !s.wraps)
        #expect(s.intrinsicContentSize == CGSize(width: 94, height: 32))
    }

    @Test func tappingTheHalvesSteps() {
        let s = UIStepper()
        let (_, d) = host(s, at: CGRect(x: 100, y: 100, width: 94, height: 32))
        let log = EventLog(s)
        d.tap(CGPoint(x: 170, y: 116))
        d.time += 1
        d.tap(CGPoint(x: 170, y: 116))
        #expect(s.value == 2)
        #expect(log.count("valueChanged") == 2)
        d.time += 1
        d.tap(CGPoint(x: 120, y: 116))
        #expect(s.value == 1)
        // At the minimum the − half does nothing.
        s.value = 0
        d.time += 1
        d.tap(CGPoint(x: 120, y: 116))
        #expect(s.value == 0)
        #expect(log.count("valueChanged") == 3)
    }

    @Test func wrapsAroundTheRange() {
        let s = UIStepper()
        s.maximumValue = 3
        s.wraps = true
        s.value = 3
        let (_, d) = host(s, at: CGRect(x: 100, y: 100, width: 94, height: 32))
        d.tap(CGPoint(x: 170, y: 116))
        #expect(s.value == 0)
        d.time += 1
        d.tap(CGPoint(x: 120, y: 116))
        #expect(s.value == 3)
        // A step that would pass an end lands on the other end, not on the end it passes.
        s.maximumValue = 10
        s.stepValue = 3
        s.value = 9
        d.time += 1
        d.tap(CGPoint(x: 170, y: 116))
        #expect(s.value == 0)
        s.value = 1
        d.time += 1
        d.tap(CGPoint(x: 120, y: 116))
        #expect(s.value == 10)
    }

    @Test func autorepeatStepsWhileHeld() {
        let s = UIStepper()
        let (_, d) = host(s, at: CGRect(x: 100, y: 100, width: 94, height: 32))
        let id = ScrollTouchDriver.newID()
        d.send(id, .began, CGPoint(x: 170, y: 116))
        #expect(s.value == 1)
        for _ in 0..<5 { s._autorepeatFire() }
        #expect(s.value == 6)
        d.time += 0.1
        d.send(id, .ended, CGPoint(x: 170, y: 116))
        // Once lifted, a pending repeat does nothing.
        s._autorepeatFire()
        #expect(s.value == 6)
    }

    @Test func nonContinuousSendsOnceOnRelease() {
        let s = UIStepper()
        s.isContinuous = false
        let (_, d) = host(s, at: CGRect(x: 100, y: 100, width: 94, height: 32))
        let log = EventLog(s)
        let id = ScrollTouchDriver.newID()
        d.send(id, .began, CGPoint(x: 170, y: 116))
        s._autorepeatFire()
        s._autorepeatFire()
        #expect(log.count("valueChanged") == 0)
        d.send(id, .ended, CGPoint(x: 170, y: 116))
        #expect(s.value == 3)
        #expect(log.count("valueChanged") == 1)
    }

    @Test func screenReadersSeeTwoButtons() {
        let s = UIStepper()
        _ = host(s, at: CGRect(x: 100, y: 100, width: 94, height: 32))
        #expect(!s.isAccessibilityElement)
        let elements = s.accessibilityElements as? [UIAccessibilityElement] ?? []
        #expect(elements.count == 2)
        #expect(elements.map(\.accessibilityLabel) == ["Decrement", "Increment"])
        #expect(elements[0].accessibilityTraits.contains(.notEnabled))
        #expect(elements[1].accessibilityActivate())
        #expect(s.value == 1)
        #expect(elements[1].accessibilityValue == "1")
    }
}
}

extension SharedStateTests {
@MainActor @Suite struct SegmentedControlTests {
    @Test func itemsAndDefaults() {
        let s = UISegmentedControl(items: ["One", "Two", "Three"])
        #expect(s.numberOfSegments == 3)
        #expect(s.selectedSegmentIndex == UISegmentedControl.noSegment)
        #expect(s.titleForSegment(at: 1) == "Two")
        #expect(s.intrinsicContentSize.height == 32)
        #expect(s.intrinsicContentSize.width > 3 * 24)
    }

    @Test func tappingASegmentSelectsIt() {
        let s = UISegmentedControl(items: ["One", "Two", "Three"])
        s.selectedSegmentIndex = 0
        let (_, d) = host(s, at: CGRect(x: 0, y: 100, width: 300, height: 32))
        let log = EventLog(s)
        d.tap(CGPoint(x: 250, y: 116))
        #expect(s.selectedSegmentIndex == 2)
        #expect(log.count("valueChanged") == 1)
        #expect(log.count("primary") == 1)
        // Tapping the selected segment again changes nothing.
        d.time += 1
        d.tap(CGPoint(x: 250, y: 116))
        #expect(log.count("valueChanged") == 1)
    }

    @Test func draggingTheSelectionMovesIt() {
        let s = UISegmentedControl(items: ["One", "Two", "Three"])
        s.selectedSegmentIndex = 0
        let (_, d) = host(s, at: CGRect(x: 0, y: 100, width: 300, height: 32))
        d.drag(from: CGPoint(x: 50, y: 116), to: CGPoint(x: 150, y: 116))
        #expect(s.selectedSegmentIndex == 1)
    }

    @Test func disabledSegmentsCantBeChosen() {
        let s = UISegmentedControl(items: ["One", "Two"])
        s.setEnabled(false, forSegmentAt: 1)
        let (_, d) = host(s, at: CGRect(x: 0, y: 100, width: 200, height: 32))
        d.tap(CGPoint(x: 150, y: 116))
        #expect(s.selectedSegmentIndex == UISegmentedControl.noSegment)
        #expect(!s.isEnabledForSegment(at: 1))
    }

    @Test func insertingAndRemovingKeepsTheSelection() {
        let s = UISegmentedControl(items: ["A", "B"])
        s.selectedSegmentIndex = 1
        s.insertSegment(withTitle: "Z", at: 0, animated: false)
        #expect(s.selectedSegmentIndex == 2)
        #expect(s.titleForSegment(at: 2) == "B")
        s.removeSegment(at: 2, animated: true)
        #expect(s.selectedSegmentIndex == UISegmentedControl.noSegment)
        s.removeAllSegments()
        #expect(s.numberOfSegments == 0)
    }

    @Test func actionsRunWhenTheirSegmentIsChosen() {
        var ran: [String] = []
        let s = UISegmentedControl(frame: .zero, actions: [
            UIAction(title: "Left") { _ in ran.append("left") },
            UIAction(title: "Right", identifier: UIAction.Identifier("right")) { _ in ran.append("right") },
        ])
        #expect(s.numberOfSegments == 2)
        #expect(s.segmentIndex(identifiedBy: UIAction.Identifier("right")) == 1)
        let (_, d) = host(s, at: CGRect(x: 0, y: 100, width: 200, height: 32))
        d.tap(CGPoint(x: 150, y: 116))
        #expect(ran == ["right"])
        #expect(s.actionForSegment(at: 0)?.title == "Left")
    }

    @Test func momentaryControlsSendEveryTap() {
        let s = UISegmentedControl(items: ["A", "B"])
        s.isMomentary = true
        let (_, d) = host(s, at: CGRect(x: 0, y: 100, width: 200, height: 32))
        let log = EventLog(s)
        // The tapped segment is the selected one while the actions run, and nothing is selected after.
        var seen: [Int] = []
        s.addAction(UIAction { [unowned s] _ in seen.append(s.selectedSegmentIndex) }, for: .valueChanged)
        d.tap(CGPoint(x: 50, y: 116))
        d.time += 1
        d.tap(CGPoint(x: 50, y: 116))
        d.time += 1
        d.tap(CGPoint(x: 150, y: 116))
        #expect(log.count("valueChanged") == 3)
        #expect(seen == [0, 0, 1])
        #expect(s.selectedSegmentIndex == UISegmentedControl.noSegment)
        let elements = s.accessibilityElements as? [UIAccessibilityElement] ?? []
        #expect(elements.allSatisfy { !$0.accessibilityTraits.contains(.selected) })
    }

    @Test func widths() {
        let s = UISegmentedControl(items: ["A", "A much longer title"])
        s.apportionsSegmentWidthsByContent = true
        let (_, _) = host(s, at: CGRect(x: 0, y: 100, width: 300, height: 32))
        let labels = s.subviews.compactMap { $0 as? UILabel }.sorted { $0.frame.minX < $1.frame.minX }
        #expect(labels.count == 2)
        // The long title's segment is the wider one, so its center is right of the middle.
        #expect(labels[1].frame.midX > 150)
        s.setWidth(40, forSegmentAt: 0)
        #expect(s.widthForSegment(at: 0) == 40)
        s.apportionsSegmentWidthsByContent = false
        s.layoutIfNeeded()
        #expect(abs(labels[0].frame.midX - 20) < 1)
    }

    @Test func titleAttributesApply() {
        let s = UISegmentedControl(items: ["A", "B"])
        s.setTitleTextAttributes([.foregroundColor: UIColor.systemRed], for: .normal)
        s.setTitleTextAttributes([.font: UIFont.systemFont(ofSize: 20)], for: .selected)
        s.selectedSegmentIndex = 1
        _ = host(s, at: CGRect(x: 0, y: 100, width: 200, height: 32))
        let labels = s.subviews.compactMap { $0 as? UILabel }.sorted { $0.frame.minX < $1.frame.minX }
        let font = labels[1].attributedText?.attribute(.font, at: 0, effectiveRange: nil) as? UIFont
        #expect(font?.pointSize == 20)
        let color = labels[0].attributedText?.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor
        #expect(color == UIColor.systemRed.resolvedColor(with: s.traitCollection))
        #expect(s.titleTextAttributes(for: .selected)?[.font] != nil)
    }

    @Test func segmentsAreButtonsForScreenReaders() {
        let s = UISegmentedControl(items: ["One", "Two"])
        s.selectedSegmentIndex = 0
        _ = host(s, at: CGRect(x: 0, y: 100, width: 200, height: 32))
        let elements = s.accessibilityElements as? [UIAccessibilityElement] ?? []
        #expect(elements.map(\.accessibilityLabel) == ["One", "Two"])
        #expect(elements[0].accessibilityTraits.contains(.selected))
        #expect(elements[1].accessibilityValue == "2 of 2")
        #expect(elements[1].accessibilityActivate())
        #expect(s.selectedSegmentIndex == 1)
    }
}
}

extension SharedStateTests {
@MainActor @Suite struct ProgressAndActivityTests {
    @Test func progressClampsAndLaysOut() {
        let p = UIProgressView(progressViewStyle: .default)
        p.frame = CGRect(x: 0, y: 0, width: 200, height: 4)
        p.progress = 1.5
        #expect(p.progress == 1)
        p.setProgress(0.25, animated: true)
        p.layoutIfNeeded()
        #expect(p.progress == 0.25)
        let bar = p.subviews[1]
        #expect(bar.frame.width == 50)
        #expect(p.accessibilityValue == "25%")
        #expect(p.intrinsicContentSize.height == 4)
    }

    @Test func observedProgressSetsTheProgress() {
        let p = UIProgressView()
        let progress = Progress(totalUnitCount: 10)
        progress.completedUnitCount = 4
        p.observedProgress = progress
        #expect(abs(p.progress - 0.4) < 0.0001)
    }

    @Test func spinnerHidesWhenStoppedAndTurns() {
        let a = UIActivityIndicatorView(style: .large)
        #expect(a.frame.size == CGSize(width: 37, height: 37))
        #expect(a.isHidden)
        #expect(!a.isAnimating)
        _ = host(a, at: CGRect(x: 10, y: 10, width: 37, height: 37))
        a.startAnimating()
        #expect(a.isAnimating && !a.isHidden)
        a._advance(to: 0.5)
        #expect(a._currentStep == 4)
        #expect(a.accessibilityLabel == "In progress")
        a.stopAnimating()
        #expect(a.isHidden)
        a.hidesWhenStopped = false
        #expect(!a.isHidden)
        #expect(UIActivityIndicatorView(style: .medium).intrinsicContentSize == CGSize(width: 20, height: 20))
        #expect(a.color != nil)
    }
}
}

extension SharedStateTests {
@MainActor @Suite struct PageControlTests {
    @Test func tapsMoveOnePage() {
        let p = UIPageControl()
        p.numberOfPages = 5
        p.currentPage = 2
        let (_, d) = host(p, at: CGRect(x: 0, y: 100, width: 400, height: 26))
        let log = EventLog(p)
        d.tap(CGPoint(x: 390, y: 113))
        #expect(p.currentPage == 3)
        d.time += 1
        d.tap(CGPoint(x: 10, y: 113))
        d.time += 1
        d.tap(CGPoint(x: 10, y: 113))
        #expect(p.currentPage == 1)
        #expect(log.count("valueChanged") == 3)
    }

    @Test func draggingScrubs() {
        let p = UIPageControl()
        p.numberOfPages = 5
        let (_, d) = host(p, at: CGRect(x: 0, y: 100, width: 400, height: 26))
        d.drag(from: CGPoint(x: 168, y: 113), to: CGPoint(x: 260, y: 113))
        #expect(p.currentPage == 4)
        #expect(p.interactionState == .none)
    }

    @Test func sizesAndSinglePage() {
        let p = UIPageControl()
        #expect(p.size(forNumberOfPages: 3) == CGSize(width: 3 * 7 + 2 * 9 + 24, height: 26))
        p.numberOfPages = 1
        p.hidesForSinglePage = true
        #expect(p.subviews.filter { !$0.isHidden && $0.frame.width == 7 }.isEmpty)
        p.currentPage = 5
        #expect(p.currentPage == 0)
    }

    @Test func deferredDisplay() {
        let p = UIPageControl()
        p.numberOfPages = 3
        p.defersCurrentPageDisplay = true
        p.accessibilityIncrement()
        #expect(p.currentPage == 1)
        #expect(p.accessibilityValue == "page 2 of 3")
        p.updateCurrentPageDisplay()
        #expect(p.currentPage == 1)
    }
}
}

extension SharedStateTests {
@MainActor @Suite struct ButtonConfigurationTests {
    /// Layout must settle: re-applying unchanged content mustn't ask for another pass, or the
    /// window would lay out again on every frame.
    @Test func layoutSettles() {
        var config = UIButton.Configuration.filled()
        config.title = "Save"
        config.subtitle = "Now"
        config.image = _testImage(16)
        config.showsActivityIndicator = false
        let configured = UIButton(configuration: config)
        var loading = config
        loading.showsActivityIndicator = true
        let spinning = UIButton(configuration: loading)
        let classic = UIButton(type: .system)
        classic.setTitle("Classic", for: .normal)
        classic.setImage(_testImage(16), for: .normal)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        window.isHidden = false
        for (i, b) in [configured, spinning, classic].enumerated() {
            b.frame = CGRect(x: 0, y: CGFloat(i) * 60, width: 200, height: 50)
            window.addSubview(b)
        }
        window.layoutIfNeeded()
        for b in [configured, spinning, classic] { b.setNeedsLayout() }
        window.layoutIfNeeded()
        #expect(!window.layer.needsLayout())
        for b in [configured, spinning, classic] { #expect(!b.layer.needsLayout()) }
    }

    @Test func filledButtonColorsAndSize() {
        var config = UIButton.Configuration.filled()
        config.title = "Continue"
        let b = UIButton(configuration: config)
        _ = host(b, at: CGRect(x: 0, y: 0, width: 200, height: 50))
        let size = b.intrinsicContentSize
        #expect(size.height >= 34 && size.height <= 36)
        #expect(b.titleLabel?.superview === b)
        let color = b.titleLabel?.attributedText?.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor
        #expect(color == UIColor.white)
        let background = b._configBackground
        #expect(background?.backgroundColor == UIColor.systemBlue.resolvedColor(with: b.traitCollection))
        #expect(background?.layer.cornerRadius == 8)
        #expect(b.currentTitle == "Continue")
        #expect(b.accessibilityLabel == "Continue")
    }

    @Test func stylesDifferInTheirFills() {
        func fill(_ c: UIButton.Configuration) -> UIColor? {
            var c = c
            c.title = "X"
            let b = UIButton(configuration: c)
            _ = host(b, at: CGRect(x: 0, y: 0, width: 100, height: 40))
            return b._configBackground?.backgroundColor
        }
        #expect(fill(.plain()) == nil)
        #expect(fill(.gray()) == UIColor.tertiarySystemFill.resolvedColor(with: UITraitCollection.current))
        #expect(fill(.tinted()) != nil)
        var custom = UIButton.Configuration.filled()
        custom.baseBackgroundColor = .systemGreen
        #expect(fill(custom) == UIColor.systemGreen.resolvedColor(with: UITraitCollection.current))
    }

    @Test func subtitleAndImagePlacement() {
        var config = UIButton.Configuration.plain()
        config.title = "Title"
        config.subtitle = "Subtitle"
        config.titlePadding = 4
        config.image = _testImage(20)
        config.imagePlacement = .top
        config.imagePadding = 6
        let b = UIButton(configuration: config)
        _ = host(b, at: CGRect(x: 0, y: 0, width: 200, height: 120))
        b.layoutIfNeeded()
        let image = b.imageView!.frame, title = b.titleLabel!.frame, subtitle = b.subtitleLabel!.frame
        #expect(image.maxY + 6 == title.minY)
        #expect(title.maxY + 4 == subtitle.minY)
        #expect(abs(image.midX - 100) < 1)
        #expect(b.subtitleLabel?.text == "Subtitle")
    }

    @Test func contentInsetsFollowTheSize() {
        var config = UIButton.Configuration.filled()
        #expect(config.contentInsets == NSDirectionalEdgeInsets(top: 7, leading: 12, bottom: 7, trailing: 12))
        config.buttonSize = .large
        #expect(config.contentInsets.leading == 20)
        config.contentInsets = .zero
        config.buttonSize = .small
        #expect(config.contentInsets == .zero)
        config.setDefaultContentInsets()
        #expect(config.contentInsets.leading == 10)
    }

    @Test func updateHandlerRunsOnStateChanges() {
        var calls = 0
        let b = UIButton(configuration: .gray())
        b.configurationUpdateHandler = { button in
            calls += 1
            var c = button.configuration
            c?.title = button.isHighlighted ? "Pressed" : "Idle"
            button.configuration = c
        }
        let (_, d) = host(b, at: CGRect(x: 100, y: 100, width: 100, height: 44))
        #expect(b.configuration?.title == "Idle")
        let before = calls
        let id = ScrollTouchDriver.newID()
        d.send(id, .began, CGPoint(x: 150, y: 120))
        b.layoutIfNeeded()
        #expect(b.configuration?.title == "Pressed")
        d.send(id, .ended, CGPoint(x: 150, y: 120))
        b.layoutIfNeeded()
        #expect(b.configuration?.title == "Idle")
        #expect(calls == before + 2)
    }

    @Test func activityIndicatorAndTransformer() {
        var config = UIButton.Configuration.borderedProminent()
        config.title = "Saving"
        config.showsActivityIndicator = true
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var out = incoming
            out.font = UIFont.systemFont(ofSize: 22, weight: .bold)
            return out
        }
        let b = UIButton(configuration: config)
        _ = host(b, at: CGRect(x: 0, y: 0, width: 200, height: 60))
        let spinner = b.subviews.compactMap { $0 as? UIActivityIndicatorView }.first
        #expect(spinner?.isAnimating == true)
        let font = b.titleLabel?.attributedText?.attribute(.font, at: 0, effectiveRange: nil) as? UIFont
        #expect(font?.pointSize == 22)
    }

    @Test func primaryActionAndRole() {
        var tapped = 0
        let b = UIButton(configuration: .plain(), primaryAction: UIAction(title: "Delete") { _ in tapped += 1 })
        b.role = .destructive
        let (_, d) = host(b, at: CGRect(x: 100, y: 100, width: 100, height: 44))
        #expect(b.configuration?.title == "Delete")
        let color = b.titleLabel?.attributedText?.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor
        #expect(color == UIColor.systemRed.resolvedColor(with: b.traitCollection))
        d.tap(CGPoint(x: 150, y: 120))
        #expect(tapped == 1)
    }

    @Test func clearingTheConfigurationRestoresTheClassicLook() {
        let b = UIButton(configuration: .filled())
        b.configuration?.title = "Configured"
        _ = host(b, at: CGRect(x: 0, y: 0, width: 200, height: 50))
        b.configuration = nil
        b.setTitle("Classic", for: .normal)
        b.layoutIfNeeded()
        #expect(b._configBackground == nil)
        #expect(b.titleLabel?.text == "Classic")
        #expect(b.subtitleLabel == nil)
    }

    @Test func attributeContainerScope() {
        var container = AttributeContainer()
        container.font = UIFont.systemFont(ofSize: 12)
        container.foregroundColor = .systemPink
        let attributes = _UIKitAttributedText.attributes(container)
        #expect((attributes[.font] as? UIFont)?.pointSize == 12)
        var text = AttributedString("Hi")
        text.foregroundColor = .systemGreen
        let ns = _UIKitAttributedText.nsAttributedString(text, defaults: [.font: UIFont.systemFont(ofSize: 9)])
        #expect(ns.string == "Hi")
        #expect((ns.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)?.pointSize == 9)
        let green = ns.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor
        #expect(green?.resolvedColor(with: .current) == UIColor.systemGreen.resolvedColor(with: .current))
    }

    @Test func systemTypeGlyphs() {
        let close = UIButton(type: .close)
        #expect(close.intrinsicContentSize == CGSize(width: 30, height: 30))
        #expect(close.currentImage != nil)
        let info = UIButton(type: .detailDisclosure)
        #expect(info.intrinsicContentSize == CGSize(width: 22, height: 22))
        #expect(info.currentImage?.renderingMode == .alwaysTemplate)
        let add = UIButton(type: .contactAdd)
        add.setImage(_testImage(10), for: .normal)
        #expect(add.currentImage?.size == CGSize(width: 10, height: 10))
    }

    @Test func menuIsStoredAndPointerIsANoOp() {
        let b = UIButton(type: .system)
        b.isPointerInteractionEnabled = true
        #expect(b.isPointerInteractionEnabled)
        #expect(b.menu == nil)
        #expect(b.role == .normal)
        #expect(b.behavioralStyle == .pad)
    }

    /// A menu-as-primary-action button shows its menu on a tap instead of sending its actions: its
    /// recognizer takes the touch as it comes down, so the control never tracks it and sends no events at all
    /// (a touch that reaches the button anyway ends with a cancel, see UIButton.touchesEnded).
    @Test func menuPrimaryActionTakesTheTap() {
        let b = UIButton(type: .system)
        b.setTitle("Menu", for: .normal)
        let menu = UIMenu()
        b.menu = menu
        b.showsMenuAsPrimaryAction = true
        let (_, d) = host(b, at: CGRect(x: 0, y: 0, width: 100, height: 44))
        let log = EventLog(b, [("primary", .primaryActionTriggered), ("touchUpInside", .touchUpInside), ("cancel", .touchCancel),
                               ("down", .touchDown)])
        defer {
            _MenuPresentation.dismissAll(animated: false)
            for p in _MenuPresentation.active { p.removeFromSuperview() }
            _MenuPresentation.active = []
        }
        d.tap(CGPoint(x: 50, y: 22))
        #expect(_MenuPresentation.active.contains { !$0.isDismissing })
        #expect(log.count("primary") == 0 && log.count("touchUpInside") == 0)
        #expect(log.count("down") == 0 && log.count("cancel") == 0)
        #expect(!b.isTracking && !b.isHighlighted)
    }

    /// Per-state titles and images set the classic way show on a configured button, over the configuration's.
    @Test func classicTitlesOverrideTheConfiguration() {
        var config = UIButton.Configuration.filled()
        config.title = "Config"
        let b = UIButton(configuration: config)
        b.setTitle("Classic", for: .normal)
        b.setTitle("Down", for: .highlighted)
        _ = host(b, at: CGRect(x: 0, y: 0, width: 200, height: 44))
        #expect(b.currentTitle == "Classic")
        #expect(b.titleLabel?.text == "Classic")
        b.isHighlighted = true
        b.layoutIfNeeded()
        #expect(b.titleLabel?.text == "Down")
        b.isHighlighted = false
        b.setTitle(nil, for: .normal)
        b.setTitle(nil, for: .highlighted)
        b.setAttributedTitle(NSAttributedString(string: "Styled", attributes: [.kern: CGFloat(2)]), for: .normal)
        b.layoutIfNeeded()
        #expect(b.titleLabel?.attributedText?.string == "Styled")
        // The configuration's font and color fill in what the attributed title leaves out.
        #expect(b.titleLabel?.attributedText?.attribute(.font, at: 0, effectiveRange: nil) != nil)
        #expect(b.titleLabel?.attributedText?.attribute(.kern, at: 0, effectiveRange: nil) as? CGFloat == 2)
        b.setAttributedTitle(nil, for: .normal)
        b.layoutIfNeeded()
        #expect(b.titleLabel?.text == "Config")
        let image = _testImage(12)
        b.setImage(image, for: .normal)
        b.layoutIfNeeded()
        #expect(b.currentImage === image)
        #expect(b.imageView?.image === image)
    }

    /// A configuration set from the update handler doesn't ask for another update, so layout settles.
    @Test func updateHandlerSettingTheConfigurationSettles() {
        let b = UIButton(configuration: .filled())
        var calls = 0
        b.configurationUpdateHandler = { button in
            calls += 1
            var c = button.configuration
            c?.title = button.isHighlighted ? "Pressed" : "Idle"
            button.configuration = c
        }
        let (window, _) = host(b, at: CGRect(x: 0, y: 0, width: 200, height: 44))
        window.layoutIfNeeded()
        window.layoutIfNeeded()
        #expect(calls == 1)
        #expect(b.currentTitle == "Idle")
        b.isHighlighted = true
        window.layoutIfNeeded()
        window.layoutIfNeeded()
        #expect(calls == 2)
        #expect(b.currentTitle == "Pressed")
        #expect(!b.layer.needsLayout())
    }

    @Test func backgroundConfiguration() {
        var bg = UIBackgroundConfiguration.clear()
        #expect(bg.backgroundColor == .clear)
        bg.backgroundColor = .systemRed
        bg.backgroundColorTransformer = UIConfigurationColorTransformer { $0.withAlphaComponent(0.5) }
        let resolved = bg.resolvedBackgroundColor(for: .systemBlue)
        var alpha: CGFloat = 0
        resolved.getWhite(nil, alpha: &alpha)
        #expect(alpha == 0.5)
        #expect(UIBackgroundConfiguration.listGroupedCell().backgroundColor != nil)
        var config = UIButton.Configuration.plain()
        config.title = "Bordered"
        config.background.strokeWidth = 2
        config.background.strokeColor = .systemOrange
        config.cornerStyle = .capsule
        let b = UIButton(configuration: config)
        _ = host(b, at: CGRect(x: 0, y: 0, width: 200, height: 40))
        #expect(b._configBackground?.layer.borderWidth == 2)
        #expect(b._configBackground?.layer.cornerRadius == 20)
    }
}
}

extension SharedStateTests {
@MainActor @Suite struct ColorWellTests {
    @Test func colorWell() {
        let w = UIColorWell()
        #expect(w.intrinsicContentSize == CGSize(width: 28, height: 28))
        #expect(w.selectedColor == nil)
        w.selectedColor = .systemRed
        #expect(w.accessibilityValue?.hasPrefix("red 100%") == true)
        #expect(w.supportsAlpha)
        let (_, d) = host(w, at: CGRect(x: 10, y: 10, width: 28, height: 28))
        let log = EventLog(w)
        d.tap(CGPoint(x: 24, y: 24))
        #expect(log.count("touchUpInside") == 1)
    }
}
}

extension SharedStateTests {
/// A stack sized by its layout margins that runs off the bottom of the window (as cards in a scrolling
/// column do) must settle: the part beyond the window isn't unsafe area.
@MainActor @Suite struct ScrolledMarginsTests {
    @Test func marginsRelativeStackBelowTheWindowSettles() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 300))
        window.isHidden = false
        let scrollView = UIScrollView(frame: window.bounds)
        window.addSubview(scrollView)
        let column = UIStackView()
        column.axis = .vertical
        column.spacing = 12
        column.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(column)
        NSLayoutConstraint.activate([
            column.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 16),
            column.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -16),
            column.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 16),
            column.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -16),
        ])
        var cards: [UIStackView] = []
        for _ in 0..<4 {
            let card = UIStackView(arrangedSubviews: [UISwitch(), UIColorWell()])
            card.axis = .vertical
            card.spacing = 12
            card.isLayoutMarginsRelativeArrangement = true
            card.layoutMargins = UIEdgeInsets(top: 12, left: 16, bottom: 12, right: 16)
            column.addArrangedSubview(card)
            cards.append(card)
        }
        window.layoutIfNeeded()
        let size = scrollView.contentSize
        for _ in 0..<3 { window.layoutIfNeeded() }
        #expect(scrollView.contentSize == size)
        #expect(!window.layer.needsLayout())
        // 12 + 31 + 12 + 28 + 12 for every card, wherever it is.
        for card in cards { #expect(card.frame.height == 95) }
    }
}
}

/// A platform accessibility service that reads the tree, as TalkBack's bridge does.
private final class ControlsTreeService: AccessibilityService {
    var exposesElements = true
    weak var treeClient: (any AccessibilityTreeClient)?
    func currentSettings() -> AccessibilitySettings { AccessibilitySettings() }
    func announce(_ text: String) {}
    func update(_ tree: AccessibilityTree) {}
    func send(_ event: AccessibilityEvent) {}
}

extension SharedStateTests {
/// Regression tests for the controls.
@MainActor @Suite struct ControlsReviewTests {
    /// The tree builder reads `accessibilityElements`, and the stepper and segmented control place their
    /// elements there: doing so again with the same frames mustn't ask for another tree, or the builder
    /// would rebuild on every turn of the main queue while a screen reader is on.
    @Test func readingElementsLeavesTheAccessibilityTreeAtRest() async {
        let stepper = UIStepper()
        let segmented = UISegmentedControl(items: ["One", "Two"])
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        window.isHidden = false
        stepper.frame = CGRect(x: 10, y: 10, width: 94, height: 32)
        segmented.frame = CGRect(x: 10, y: 60, width: 200, height: 32)
        window.addSubview(stepper)
        window.addSubview(segmented)
        window.layoutIfNeeded()
        // Place the elements once; then wait out any update another test left pending.
        _ = stepper.accessibilityElements
        _ = segmented.accessibilityElements
        let builder = _AccessibilityTree.shared
        while builder.updateScheduled { await Task.yield() }
        // No suspension from here on, so nothing else can schedule an update.
        let platform = HeadlessPlatform()
        platform.accessibility = ControlsTreeService()
        Platforms.current = platform
        defer { Platforms.current = HeadlessPlatform() }
        let tree = builder.build(windows: [window], scale: 1)
        #expect(tree.ordered.filter(\.isFocusable).compactMap(\.label) == ["Decrement", "Increment", "One", "Two"])
        #expect(!builder.updateScheduled)
        // A frame that does change still asks for a new tree.
        segmented.frame.size.width = 300
        _ = segmented.accessibilityElements
        #expect(builder.updateScheduled)
    }

    /// iOS only objects to a minimum above the maximum: equal ends are fine (and come up while setting a
    /// range above the default 0...100 in two steps).
    @Test func stepperRangeEndsMayMeet() {
        let s = UIStepper()
        s.minimumValue = 100
        #expect(s.value == 100)
        s.maximumValue = 200
        s.value = 150
        s.maximumValue = 100
        #expect(s.value == 100 && s.minimumValue == 100 && s.maximumValue == 100)
    }

    @Test func switchIsMirroredRightToLeft() {
        let s = UISwitch()
        s.semanticContentAttribute = .forceRightToLeft
        let (_, d) = host(s, at: CGRect(x: 100, y: 100, width: 51, height: 31))
        #expect(s.subviews[1].frame.minX == 22, "off is at the right")
        s.isOn = true
        #expect(s.subviews[1].frame.minX == 2, "on is at the left")
        // Dragging to the right turns it off.
        d.drag(from: CGPoint(x: 110, y: 115), to: CGPoint(x: 145, y: 115))
        #expect(!s.isOn)
    }

    /// The platter is a light fill under dots that keep their colors, not white dots on a dark capsule.
    @Test func prominentPageControlKeepsItsDotColors() {
        let p = UIPageControl()
        p.numberOfPages = 3
        p.backgroundStyle = .prominent
        _ = host(p, at: CGRect(x: 0, y: 100, width: 200, height: 26))
        let traits = p.traitCollection
        let platter = p.subviews[0]
        #expect(platter.alpha == 1)
        #expect(platter.backgroundColor == UIColor.tertiarySystemFill.resolvedColor(with: traits))
        let dots = p.subviews.compactMap { $0 as? UIImageView }
        #expect(dots.count == 3)
        #expect(dots[0].backgroundColor == UIColor.label.resolvedColor(with: traits))
        #expect(dots[1].backgroundColor == UIColor.tertiaryLabel.resolvedColor(with: traits))
    }

    /// With `automaticallyUpdatesConfiguration` off the button shows its configuration as set, whatever its
    /// state, but still runs the update handler on state changes.
    @Test func automaticUpdatesCanBeTurnedOff() {
        var config = UIButton.Configuration.filled()
        config.title = "Go"
        let b = UIButton(configuration: config)
        b.automaticallyUpdatesConfiguration = false
        var calls = 0
        b.configurationUpdateHandler = { _ in calls += 1 }
        _ = host(b, at: CGRect(x: 0, y: 0, width: 120, height: 44))
        let normal = b._configBackground?.backgroundColor
        #expect(normal != nil && calls == 1)
        b.isHighlighted = true
        b.layoutIfNeeded()
        #expect(calls == 2)
        #expect(b._configBackground?.backgroundColor == normal)
        b.automaticallyUpdatesConfiguration = true
        b.layoutIfNeeded()
        #expect(b._configBackground?.backgroundColor != normal)
    }

    @Test func buttonsReadTheirGlyphsAndSubtitles() {
        #expect(UIButton(type: .close).accessibilityLabel == "Close")
        #expect(UIButton(type: .detailDisclosure).accessibilityLabel == "More Info")
        #expect(UIButton(type: .contactAdd).accessibilityLabel == "Add")
        #expect(UIButton(type: .system).accessibilityLabel == nil)
        let close = UIButton(type: .close)
        close.setTitle("Dismiss", for: .normal)
        #expect(close.accessibilityLabel == "Dismiss")
        close.accessibilityLabel = "Hide"
        #expect(close.accessibilityLabel == "Hide")
        var config = UIButton.Configuration.plain()
        config.title = "Favorites"
        config.subtitle = "12 items"
        #expect(UIButton(configuration: config).accessibilityLabel == "Favorites, 12 items")
    }

    /// An empty progress bar isn't drawn at all (its rounded ends would show as a sliver), and comes back.
    @Test func emptyProgressBarIsHidden() {
        let p = UIProgressView(progressViewStyle: .default)
        _ = host(p, at: CGRect(x: 0, y: 0, width: 200, height: 4))
        let bar = p.subviews[1]
        #expect(bar.isHidden)
        p.setProgress(0.5, animated: true)
        #expect(!bar.isHidden && bar.frame.width == 100)
        p.progress = 0
        #expect(bar.isHidden)
        p.progress = 0.25
        #expect(!bar.isHidden)
    }

    /// Controls resolve their colors for their own traits once they're in a window: inside a dark container
    /// they get the dark values.
    @Test func controlsUseTheirOwnTraitsForColors() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        window.isHidden = false
        let dark = UIView(frame: window.bounds)
        dark.overrideUserInterfaceStyle = .dark
        let traits = UITraitCollection(userInterfaceStyle: .dark)
        #expect(UIColor.label.resolvedColor(with: traits) != UIColor.label.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light)))

        let toggle = UISwitch()
        let segmented = UISegmentedControl(items: ["A", "B"])
        segmented.selectedSegmentIndex = 0
        segmented.frame = CGRect(x: 0, y: 50, width: 200, height: 32)
        let stepper = UIStepper(frame: CGRect(x: 0, y: 100, width: 94, height: 32))
        let pages = UIPageControl(frame: CGRect(x: 0, y: 150, width: 200, height: 26))
        pages.numberOfPages = 2
        let progress = UIProgressView(frame: CGRect(x: 0, y: 200, width: 200, height: 4))
        let slider = UISlider(frame: CGRect(x: 0, y: 250, width: 200, height: 31))
        let close = UIButton(type: .close)
        close.frame = CGRect(x: 0, y: 300, width: 30, height: 30)
        let lightGlyph = close.currentImage
        var config = UIButton.Configuration.gray()
        config.title = "Gray"
        let gray = UIButton(configuration: config)
        gray.frame = CGRect(x: 0, y: 350, width: 100, height: 40)
        for v in [toggle, segmented, stepper, pages, progress, slider, close, gray] as [UIView] { dark.addSubview(v) }
        window.addSubview(dark)
        window.layoutIfNeeded()

        #expect(toggle.subviews[0].backgroundColor == UIColor.secondarySystemFill.resolvedColor(with: traits))
        // The selected segment's indicator is the raised gray, not white, and titles are light.
        let indicator = segmented.subviews.first { $0.layer.shadowOpacity > 0 }
        #expect(indicator?.backgroundColor == UIColor(red: 99 / 255, green: 99 / 255, blue: 102 / 255, alpha: 1))
        let title = segmented.subviews.compactMap { $0 as? UILabel }.first?.attributedText?.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor
        #expect(title == UIColor.label.resolvedColor(with: traits))
        #expect(stepper.subviews[0].backgroundColor == UIColor.tertiarySystemFill.resolvedColor(with: traits))
        let dots = pages.subviews.compactMap { $0 as? UIImageView }
        #expect(dots.first?.backgroundColor == UIColor.label.resolvedColor(with: traits))
        #expect(progress.subviews[0].backgroundColor == UIColor.systemFill.resolvedColor(with: traits))
        #expect(slider.subviews[0].backgroundColor == UIColor.systemFill.resolvedColor(with: traits))
        #expect(close.currentImage !== lightGlyph, "the close glyph is drawn again for the dark traits")
        #expect(gray._configBackground?.backgroundColor == UIColor.tertiarySystemFill.resolvedColor(with: traits))
    }

    /// A sideways drag from a slider's thumb doesn't scroll a scroll view that scrolls sideways, even while
    /// the scroll view still holds the touch back; a drag from elsewhere on the slider scrolls.
    @Test func sliderThumbKeepsSidewaysDragsFromAScrollView() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        window.isHidden = false
        let scroll = UIScrollView(frame: CGRect(x: 0, y: 0, width: 400, height: 200))
        scroll.contentSize = CGSize(width: 1200, height: 200)
        window.addSubview(scroll)
        let slider = UISlider(frame: CGRect(x: 100, y: 80, width: 228, height: 31))
        scroll.addSubview(slider)
        window.layoutIfNeeded()
        let d = ScrollTouchDriver(window: window)
        let id = d.drag(from: CGPoint(x: 114, y: 95), to: CGPoint(x: 54, y: 95), lift: false)
        #expect(!scroll.isDragging)
        #expect(scroll.contentOffset.x == 0)
        d.send(id, .ended, CGPoint(x: 54, y: 95))
        d.time += 1
        let other = d.drag(from: CGPoint(x: 300, y: 95), to: CGPoint(x: 240, y: 95), lift: false)
        #expect(scroll.isDragging)
        #expect(scroll.contentOffset.x > 0)
        d.send(other, .ended, CGPoint(x: 240, y: 95))
    }

    /// A configured button's title wraps, as on iOS: squeezed by Auto Layout, the button grows taller to
    /// hold the lines instead of drawing them past its edges.
    @Test func wrappingTitleMakesTheButtonTaller() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        window.isHidden = false
        var config = UIButton.Configuration.filled()
        config.title = "A title much too long for a narrow button"
        let wide = UIButton(configuration: config)
        let narrow = UIButton(configuration: config)
        let row = UIStackView(arrangedSubviews: [narrow])
        row.alignment = .top
        row.translatesAutoresizingMaskIntoConstraints = false
        window.addSubview(row)
        wide.frame = CGRect(x: 0, y: 400, width: 380, height: 44)
        window.addSubview(wide)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: window.topAnchor, constant: 20),
            row.leadingAnchor.constraint(equalTo: window.leadingAnchor),
            row.widthAnchor.constraint(equalToConstant: 120),
        ])
        window.layoutIfNeeded()
        let oneLine = wide.intrinsicContentSize.height
        #expect(narrow.frame.width == 120)
        #expect(narrow.frame.height > oneLine * 1.5)
        let title = narrow.titleLabel!.frame
        #expect(title.minY >= 0 && title.maxY <= narrow.bounds.height, "the wrapped title stays inside the button")
        window.layoutIfNeeded()
        #expect(!window.layer.needsLayout())
        // A title that can't wrap keeps one line.
        narrow.configuration?.titleLineBreakMode = .byTruncatingTail
        window.layoutIfNeeded()
        #expect(narrow.frame.height == oneLine)
    }

    /// `.clear()` is a clear fill, as on iOS, and a configuration's own background has no color, so its style
    /// draws the fill until one is set.
    @Test func clearBackgroundIsClearAndStylesKeepTheirFills() {
        var filled = UIButton.Configuration.filled()
        filled.title = "Go"
        #expect(filled.background.backgroundColor == nil)
        let styled = UIButton(configuration: filled)
        _ = host(styled, at: CGRect(x: 0, y: 0, width: 120, height: 44))
        #expect(styled._configBackground?.backgroundColor == UIColor.systemBlue.resolvedColor(with: styled.traitCollection))
        filled.background = .clear()
        styled.configuration = filled
        styled.layoutIfNeeded()
        #expect(styled._configBackground?.backgroundColor?._resolved._a == 0)
    }

    /// A configuration's title and attributed title replace each other, as on iOS: a handler that sets
    /// `title` after an attributed title was set shows the new title.
    @Test func titleReplacesAttributedTitle() {
        var config = UIButton.Configuration.plain()
        config.attributedTitle = AttributedString("Styled")
        #expect(config.title == "Styled")
        let b = UIButton(configuration: config)
        _ = host(b, at: CGRect(x: 0, y: 0, width: 160, height: 44))
        #expect(b.titleLabel?.text == "Styled")
        b.configuration?.title = "Plain"
        b.layoutIfNeeded()
        #expect(b.configuration?.attributedTitle == nil)
        #expect(b.titleLabel?.text == "Plain")
        #expect(b.currentTitle == "Plain")
        b.configuration?.attributedSubtitle = AttributedString("Sub")
        b.configuration?.subtitle = "Other"
        #expect(b.configuration?.attributedSubtitle == nil && b.configuration?.subtitle == "Other")
    }

    /// Right to left, a slider's value images swap sides and the track sits between them, whatever their
    /// sizes.
    @Test func sliderTrackFollowsMirroredValueImages() {
        let s = UISlider()
        s.semanticContentAttribute = .forceRightToLeft
        s.minimumValueImage = _testImage(10)
        s.maximumValueImage = _testImage(20)
        _ = host(s, at: CGRect(x: 0, y: 0, width: 300, height: 31))
        let track = s.trackRect(forBounds: s.bounds)
        // The maximum image (20 wide) is at the left, the minimum one (10 wide) at the right, 12 points away.
        #expect(track.minX == 32)
        #expect(track.maxX == 278)
        s.value = 0
        s.layoutIfNeeded()
        let thumb = s.thumbRect(forBounds: s.bounds, trackRect: track, value: 0)
        #expect(thumb.maxX == track.maxX, "the minimum is at the right")
    }
}
}

/// A button's title shadow, as iOS draws it.
@MainActor @Suite struct ButtonTitleShadowTests {
    /// iOS gives a button's title label no shadow offset (a plain label's is a point up), so a title shadow color
    /// sits right under the title and no offset copy of it shows.
    @Test(arguments: [UIButton.ButtonType.system, .custom]) func titleShadowHasNoOffset(type: UIButton.ButtonType) throws {
        let button = UIButton(type: type)
        button.setTitle("Title", for: .normal)
        button.setTitleShadowColor(.white, for: .normal)
        button.frame = CGRect(x: 0, y: 0, width: 160, height: 44)
        button.layoutIfNeeded()
        let label = try #require(button.titleLabel)
        #expect(label.shadowOffset == .zero)
        #expect(label.shadowColor == .white)
        #expect(UILabel().shadowOffset == CGSize(width: 0, height: -1))
        // The app can still give it one.
        label.shadowOffset = CGSize(width: 1, height: 1)
        button.setTitle("Other", for: .normal)
        button.layoutIfNeeded()
        #expect(label.shadowOffset == CGSize(width: 1, height: 1))
    }
}

/// A button's template image, as iOS tints it.
@MainActor @Suite struct ButtonTemplateImageTintTests {
    private func template() -> UIImage {
        let ctx = CGContext(data: nil, width: 24, height: 24, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: 24, height: 24))
        return UIImage(cgImage: ctx.makeImage()!).withRenderingMode(.alwaysTemplate)
    }

    /// iOS tints a template image with the button's tint, whatever its title color (a custom button's default title
    /// color is white, which would hide the image on a light background), as measured on an iOS 27 simulator.
    @Test(arguments: [UIButton.ButtonType.system, .custom], [nil, UIColor.green])
    func aTemplateImageTakesTheButtonsTint(type: UIButton.ButtonType, titleColor: UIColor?) throws {
        let button = UIButton(type: type)
        button.frame = CGRect(x: 0, y: 0, width: 32, height: 32)
        button.tintColor = .red
        button.setImage(template(), for: .normal)
        if let titleColor { button.setTitleColor(titleColor, for: .normal) }
        button.layoutIfNeeded()
        let imageView = try #require(button.imageView)
        #expect(imageView.superview === button)
        #expect(imageView.tintColor == .red)
    }

    /// With no title, a button reads its catalog image's name with underscores as spaces; a title or an explicit label
    /// wins, and an unnamed image gives no label.
    @Test func anImageOnlyButtonReadsItsImagesName() {
        let named = template()
        named._name = "icon_arrow_fill_24"
        let button = UIButton(type: .custom)
        button.setImage(named, for: .normal)
        #expect(button.accessibilityLabel == "icon arrow fill 24")
        button.setTitle("Locate", for: .normal)
        #expect(button.accessibilityLabel == "Locate")
        button.setTitle(nil, for: .normal)
        button.accessibilityLabel = "Current location"
        #expect(button.accessibilityLabel == "Current location")

        let unnamed = UIButton(type: .custom)
        unnamed.setImage(template(), for: .normal)
        #expect(unnamed.accessibilityLabel == nil)
    }
}

extension SharedStateTests {
/// A button title's default shadow offset against a label proxy.
@MainActor @Suite struct ButtonTitleShadowAppearanceTests {
    /// UIKit's default doesn't count as set by the app: a label appearance inside buttons still applies.
    @Test func appearanceStillSetsTheOffset() throws {
        defer { _Appearance._reset() }
        UILabel.appearance(whenContainedInInstancesOf: [UIButton.self]).shadowOffset = CGSize(width: 0, height: 2)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        window.isHidden = false
        let button = UIButton(type: .custom)
        button.setTitle("Title", for: .normal)
        window.addSubview(button)
        button.layoutIfNeeded()
        window.layoutIfNeeded()
        #expect(button.titleLabel?.shadowOffset == CGSize(width: 0, height: 2))
    }
}
}
