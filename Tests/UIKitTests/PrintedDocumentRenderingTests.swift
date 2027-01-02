import Foundation
import Symbols
import Testing
@testable import QuartzCore
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct PrintedDocumentRenderingTests {
        @Test func documentKeepsShadingResourcesDashedRulesAndUnicodePageLinks() {
            let page = CGRect(x: 0, y: 0, width: 280, height: 360)
            let gradient = CGGradient(colors: [UIColor.red.cgColor, .white, .black])
            let renderer = UIGraphicsPDFRenderer(bounds: page)
            let pdf = renderer.pdfData { output in
                output.beginPage()
                let context = output.cgContext
                context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 200, y: 50), options: [.drawsAfterEndLocation])
                context.setLineDash(phase: 1, lengths: [3, 6])
                context.setLineWidth(2)
                context.setBlendMode(.multiply)
                context.setStrokeColor(UIColor.blue.cgColor)
                context.stroke(page.insetBy(dx: 15, dy: 15))
                output.setDestinationWithName("Été", for: CGRect(x: 0, y: 0, width: 80, height: 80))
                output.beginPage()
                output.addDestination(withName: "Été", at: .zero)
                output.addDestination(withName: "Autumn", at: CGPoint(x: 60, y: 60))
                let center = CGPoint(x: page.midX, y: page.midY)
                output.cgContext.drawRadialGradient(gradient, startCenter: center, startRadius: 20,
                                                    endCenter: center, endRadius: 90, options: [.drawsBeforeStartLocation])
            }
            let parsed = ParsedPDF(pdf)
            #expect(parsed.crossReferencesAreRight)
            #expect(parsed.text.contains("/ShadingType 2") && parsed.text.contains("/ShadingType 3"))
            #expect(parsed.text.contains("/FunctionType 3") && parsed.text.contains("/Bounds [0.5]"))
            #expect(parsed.text.contains("/BM /Multiply") && parsed.text.contains("<FEFF00C9007400E9>"))
            let drawing = parsed.streams.joined(separator: "\n")
            #expect(drawing.contains("[3 6] 1 d") && drawing.contains(" sh"))
        }

        @Test func changingPrintedMarkupReflowsTextAndDecodesNumericEntities() {
            useTestFonts()
            let formatter = UIMarkupTextPrintFormatter(markupText: "<!-- export --><h2>Line &#x41;</h2><p>&#51; stops</p>")
            let renderer = UIPrintPageRenderer()
            renderer.addPrintFormatter(formatter, startingAtPageAt: 0)
            #expect(renderer.numberOfPages >= 1)
            let output = UIGraphicsPDFRenderer(bounds: renderer.paperRect).pdfData { context in
                context.beginPage()
                renderer.drawPage(at: 0, in: renderer.printableRect)
            }
            #expect(ParsedPDF(output).crossReferencesAreRight)
            formatter.removeFromPrintPageRenderer()
            #expect(formatter.printPageRenderer == nil && renderer.numberOfPages == 0)
        }

        private func advanceFrames(_ count: Int) {
            let start = CACurrentMediaTime()
            for index in 1...count {
                let time = start + Double(index) / 60
                CADisplayLink._tick(timestamp: time, duration: 1.0 / 60)
                CALayer._advanceAnimations(to: time)
            }
        }

        @Test func directionalSymbolAnimationsFinishAndRestoreTheInitialTransform() {
            let view = UIImageView(frame: CGRect(x: 0, y: 0, width: 40, height: 40))
            view.image = UIImage(systemName: "plus")
            _ = view.layer._renderNode(at: CACurrentMediaTime())
            for effect in [WiggleSymbolEffect.wiggle.left, .wiggle.down, .wiggle.counterClockwise] {
                var results: [Bool] = []
                view.addSymbolEffect(effect) { results.append($0.isFinished) }
                #expect(view.transform != .identity)
                advanceFrames(90)
                #expect(results == [true] && view.transform == .identity)
            }
            view.alpha = 0.75
            view.addSymbolEffect(.disappear.down, animated: false)
            #expect(view.alpha == 0 && view.transform != .identity)
            view.removeAllSymbolEffects(animated: false)
            view.addSymbolEffect(.appear.up, animated: false)
            #expect(view.alpha == 0.75 && view.transform == .identity)
            view.removeAllSymbolEffects(animated: false)
            var interrupted: [Bool] = []
            view.addSymbolEffect(.rotate.counterClockwise) { interrupted.append($0.isFinished) }
            advanceFrames(25)
            view.addSymbolEffect(.breathe) { interrupted.append($0.isFinished) }
            advanceFrames(65)
            view.removeAllSymbolEffects(animated: false)
            #expect(interrupted == [false, false])
            #expect(view.transform == .identity && view.alpha == 0.75)
        }
    }
}
