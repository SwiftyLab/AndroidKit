import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct ControlArchiveEdgeTests {
        @Test func anArchivedCountAndSelectedSegmentCanBeAdjustedThroughTheirAccessibilityElements() throws {
            useTestFonts()
            let oldStepper = UIStepper()
            oldStepper.value = 1
            let oldSegments = UISegmentedControl(items: ["Walk", "Train"])
            oldSegments.selectedSegmentIndex = 1
            let archive = NSKeyedArchiver(requiringSecureCoding: true)
            archive.encode(oldStepper.value, forKey: "count")
            archive.encode(oldSegments.selectedSegmentIndex, forKey: "selected")
            archive.finishEncoding()
            let coder = try NSKeyedUnarchiver(forReadingFrom: archive.encodedData)
            defer { coder.finishDecoding() }

            let stepper = UIStepper()
            stepper.value = coder.decodeDouble(forKey: "count")
            let decrease = try #require(_StepperAccessibilityElement(coder: coder))
            decrease.accessibilityContainer = stepper
            decrease.stepper = stepper
            var values = [Double]()
            stepper.addAction(UIAction { [weak stepper] _ in
                if let stepper { values.append(stepper.value) }
            }, for: .valueChanged)
            #expect(decrease.accessibilityLabel == "Decrement" && decrease.accessibilityValue == "1")
            #expect(decrease.accessibilityActivate())
            #expect(decrease.accessibilityTraits.contains(.notEnabled))
            #expect(!decrease.accessibilityActivate() && values == [0])

            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 360, height: 90))
            window.isHidden = false
            defer { window.isHidden = true }
            let segments = UISegmentedControl(items: ["Walk", "Train"])
            segments.frame = window.bounds
            window.addSubview(segments)
            segments.selectedSegmentIndex = coder.decodeInteger(forKey: "selected")
            segments.insertSegment(withTitle: "Bus", at: 1, animated: true)
            #expect(segments.selectedSegmentIndex == 2)
            let bus = try #require(_SegmentAccessibilityElement(coder: coder))
            bus.accessibilityContainer = segments
            bus.control = segments
            bus.index = 1
            #expect(bus.accessibilityLabel == "Bus" && bus.accessibilityValue == "2 of 3")
            #expect(bus.accessibilityActivate())
            #expect(segments.selectedSegmentIndex == 1 && bus.accessibilityTraits.contains(.selected))
            segments.setEnabled(false, forSegmentAt: 1)
            #expect(!bus.accessibilityActivate())
        }

        @Test func aDecodedButtonRebuildsFeedbackLayersAndReleasesThemOnDisable() throws {
            let coder = NSCoder()
            let control = UIStepper()
            let half = try #require(_ConnectedButton(coder: coder))
            let layer = try #require(_ControlStateLayer(coder: coder))
            let ripple = try #require(_Ripple(coder: coder))
            half.frame = CGRect(x: 0, y: 0, width: 42, height: 34)
            half.addSubview(layer)
            layer.layout(half.bounds, cornerRadius: 8)
            #expect(layer._ripple.frame == half.bounds && layer._ripple.layer.cornerRadius == 8)
            UIView.performWithoutAnimation {
                half.update(for: control, isPressed: true, isFocused: false, color: .blue, content: .white)
                layer.update(for: control, color: .white, isPressed: true)
                ripple.press(UIColor.red.withAlphaComponent(0.25))
                #expect(half.backgroundColor == .blue && half._stateLayer._ripple.isPressed)
                #expect(layer._ripple.isPressed && ripple.isPressed)
                #expect(ripple.alpha == 0.25 && ripple.backgroundColor == .red)
                control.isEnabled = false
                layer.update(for: control, color: .white, isPressed: true)
                half.update(for: control, isPressed: true, isFocused: false, color: .gray, content: .white)
                ripple.release()
            }
            #expect(!layer._ripple.isPressed && !half._stateLayer._ripple.isPressed)
            #expect(!ripple.isPressed && ripple.alpha == 0)
        }

        @Test func drawingViewPaintsItsBoundsWhileTheTextSurfaceForwardsTheDirtyRect() throws {
            let surface = try #require(_ControlDrawingView(coder: NSCoder()))
            surface.frame = CGRect(x: 5, y: 4, width: 36, height: 36)
            let canvas = try #require(_TextCanvasView(coder: NSCoder()))
            canvas.frame = surface.bounds
            surface.addSubview(canvas)
            let dirty = CGRect(x: 6, y: 4, width: 20, height: 22)
            var calls: [CGRect] = []
            surface.drawer = { rect in
                calls.append(rect)
                _ControlGlyph.plus(in: rect, length: 14, width: 2, color: .red)
            }
            canvas.drawHandler = { calls.append($0) }
            let image = UIGraphicsImageRenderer(size: surface.bounds.size).image { _ in
                surface.draw(dirty)
                canvas.draw(dirty)
            }
            #expect(calls == [surface.bounds, dirty])
            #expect(image.cgImage?.bitmap.pixels.contains(255) == true)

            let spinner = try #require(_IndeterminateRing(coder: NSCoder()))
            spinner.frame = surface.bounds
            spinner.stroke = 3
            spinner.color = .red
            spinner.layoutIfNeeded()
            spinner.isSpinning = true
            #expect(spinner.isSpinning && spinner.stroke == 3)
            spinner.isSpinning = false
            #expect(!spinner.isSpinning)
        }

        @Test func restoredActionCanBeReplacedWhilePreservingTheTargetEvents() throws {
            let control = try #require(_TabBarButton(coder: NSCoder()))
            let restored = try #require(UIAction(coder: NSCoder()))
            control.addAction(restored, for: .primaryActionTriggered)
            control.addTarget(nil, action: "showHelp:", for: .touchDown)
            #expect(control.allControlEvents.contains([.primaryActionTriggered, .touchDown]))
            control.sendActions(for: .primaryActionTriggered)
            var runs = 0
            let replacement = UIAction(identifier: restored.identifier) { _ in runs += 1 }
            control.addAction(replacement, for: .primaryActionTriggered)
            control.sendActions(for: .primaryActionTriggered)
            #expect(runs == 1)
            control.removeAction(identifiedBy: restored.identifier, for: .primaryActionTriggered)
            #expect(control.allControlEvents == .touchDown)
        }
    }
}
