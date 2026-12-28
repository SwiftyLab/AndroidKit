import CoreText
import UIKitPlatform
import CoreGraphics
import Foundation
@testable import QuartzCore
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct LayerStyleRenderingPathTests {
        @Test func malformedTimingOverridesCannotEraseAKeyframeSchedule() throws {
            let animation = CAKeyframeAnimation(keyPath: "position")
            animation.beginTime = 1.5
            animation.duration = 3
            animation.speed = 2
            animation.timeOffset = 0.25
            animation.repeatCount = 4
            animation.values = [CGPoint.zero, CGPoint(x: 80, y: 50)]
            for key in ["beginTime", "speed", "timeOffset", "duration", "repeatCount"] {
                animation.setValue("invalid", forKey: key)
                animation.setValue(nil, forKey: key)
            }
            let layer = CALayer()
            layer.add(animation, forKey: "route")
            defer { layer.removeAllAnimations() }
            let installed = try #require(layer.animation(forKey: "route") as? CAKeyframeAnimation)
            #expect(installed !== animation && installed.beginTime == 1.5)
            #expect(installed.timeOffset == 0.25 && installed.speed == 2)
            #expect(installed.duration == 3 && installed.repeatCount == 4)
            #expect(installed._keyframeValue(0.5) as? CGPoint == CGPoint(x: 40, y: 25))
        }

        @Test func replacingAnEmptyPathRestoresPacedPositionsAndRotation() throws {
            let animation = CAKeyframeAnimation(keyPath: "position")
            animation.path = CGMutablePath()
            animation.calculationMode = .paced
            animation.rotationMode = .rotateAuto
            #expect(animation._keyframeValue(0.5) == nil && animation._pathAngle(0.5) == nil)
            let path = CGMutablePath()
            path.move(to: CGPoint(x: 12, y: 5))
            path.addLine(to: CGPoint(x: 12, y: 45))
            animation.path = path
            #expect(animation._keyframeValue(0.5) as? CGPoint == CGPoint(x: 12, y: 25))
            let angle = try #require(animation._pathAngle(0.5))
            #expect(abs(angle - .pi / 2) < 0.0001)
        }

        @Test func clearingGradientStopsAndParallaxReturnsThePresentationToItsModel() {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            defer { CATransaction.commit() }
            let layer = CAGradientLayer()
            layer.bounds = CGRect(x: 0, y: 0, width: 80, height: 20)
            layer.position = CGPoint(x: 30, y: 25)
            layer.colors = [CGColor.black, CGColor.white]
            let original = layer._presentedValues(at: 0)
            let filled = layer._presentedGradient(at: 0, bounds: layer.bounds)
            #expect(filled.colors.count == 2)
            layer._motionOffsets = ["position.x": CGFloat(8)]
            #expect(layer._presentedValues(at: 0).position.x == 38)
            layer._motionOffsets = nil
            let reset = layer._applyingMotionOffsets(original)
            #expect(reset.position == layer.position)
            layer.colors = nil
            let clear = layer._presentedGradient(at: 0, bounds: layer.bounds)
            #expect(clear.colors.isEmpty && clear.size == filled.size)
        }
    }
}

extension SharedStateTests {
    @MainActor @Suite struct FontAndTimingValueTests {
        @Test func decodedTimingNumbersSurviveInstallationOnALayer() throws {
            let animation = CABasicAnimation(keyPath: "opacity")
            animation.fromValue = Float(0)
            animation.toValue = Float(1)
            animation.setValue(NSNumber(value: 1.5), forKey: "beginTime")
            animation.setValue(4, forKey: "duration")
            animation.setValue(Double(0.5), forKey: "speed")
            animation.setValue(Float(0.25), forKey: "timeOffset")
            animation.setValue(CGFloat(3), forKey: "repeatCount")
            let layer = CALayer()
            layer.add(animation, forKey: "fade")
            defer { layer.removeAllAnimations() }
            let copy = try #require(layer.animation(forKey: "fade"))
            #expect(copy.beginTime == 1.5 && copy.duration == 4)
            #expect(copy.speed == 0.5 && copy.timeOffset == 0.25)
            #expect(copy.repeatCount == 3)
        }

        @Test func fontQueriesBeforePlatformStartupDoNotCacheAnEmptyCatalog() {
            let host = Platforms.current
            let previous = _CTFontSystem._collection
            defer {
                Platforms.current = host
                _CTFontSystem._collection = previous
            }
            Platforms.current = nil
            _CTFontSystem._collection = nil
            _ = CTFontManagerCopyAvailablePostScriptNames()
            #expect(_CTFontSystem._collection == nil)
            Platforms.current = HeadlessPlatform()
            #expect(!CTFontManagerCopyAvailablePostScriptNames().isEmpty)
            #expect(_CTFontSystem._collection != nil)
        }

        @Test func fontURLBatchSkipsNonURLsAndReportsOnlyMissingFiles() throws {
            let missing = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".ttf")
            var errors: [NSError] = []
            var completed = false
            CTFontManagerRegisterFontURLs([NSNull(), missing as NSURL, "unparsed"], .process, true) { batch, done in
                errors.append(contentsOf: batch.compactMap { $0 as? NSError })
                completed = done
                return true
            }
            #expect(completed && errors.count == 1)
            let error = try #require(errors.first)
            #expect(error.code == CTFontManagerError.fileNotFound.rawValue)
            #expect(error.userInfo[kCTFontManagerErrorFontURLsKey as String] as? [URL] == [missing])
        }

        @Test func localizedFontLookupDoesNotInventMetadataForAMissingNameRecord() throws {
            useTestFonts()
            let source = try #require(_Fonts.collection.sources.first)
            let bytes = try Data(contentsOf: URL(fileURLWithPath: source.path))
            let descriptor = try #require(CTFontManagerCreateFontDescriptorFromData(bytes as NSData))
            let font = CTFontCreateWithFontDescriptor(descriptor, 16, nil)
            var language: Unmanaged<NSString>?
            let cid = CTFontCopyLocalizedName(font, kCTFontPostScriptCIDNameKey, &language)
            let actual = language?.takeRetainedValue()
            if cid == nil {
                #expect(actual == nil)
            } else {
                #expect(cid?.isEmpty == false)
            }
            #expect(CTFontCopyLocalizedName(font, kCTFontFullNameKey, nil)?.isEmpty == false)
        }
    }
}
