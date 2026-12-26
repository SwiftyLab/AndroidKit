import Foundation
import CoreGraphics
import UIKitFoundationShims
import FoundationNetworking
import QuartzCore
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

/// System symbol images: a small set of line icons drawn here, in the spirit of SF Symbols but not copies of
/// Apple's artwork (which isn't licensed for other platforms). Each is drawn on a 24-unit grid with strokes as
/// wide as the configuration's weight asks; `.fill` variants are solid shapes, with details cut out.
/// `UIImage(systemName:)` is nil for names that aren't here, as it is on iOS for unknown names.
enum _Symbols {
    typealias Drawing = (inout _SymbolPen) -> Void

    static func drawing(named name: String) -> Drawing? { table[name] }

    static var names: [String] { table.keys.sorted() }

    /// The stroke width on the 24-unit grid for a weight.
    static func lineWidth(_ weight: UIImage.SymbolWeight) -> CGFloat {
        switch weight {
        case .ultraLight: return 0.9
        case .thin: return 1.15
        case .light: return 1.45
        case .unspecified, .regular: return 1.75
        case .medium: return 2.0
        case .semibold: return 2.25
        case .bold: return 2.5
        case .heavy: return 2.85
        case .black: return 3.2
        }
    }

    static func scaleFactor(_ scale: UIImage.SymbolScale) -> CGFloat {
        switch scale {
        case .small: return 0.8
        case .large: return 1.28
        default: return 1
        }
    }

    private static let cacheLock = NSLock()
    nonisolated(unsafe) private static var cache: [String: (CGImage, CGFloat)] = [:]

    /// The named symbol rendered for the configuration, drawn once per name, size, weight and display scale (cells
    /// and buttons ask for the same symbols again and again).
    static func render(named name: String, _ drawing: Drawing, configuration: UIImage.SymbolConfiguration) -> (CGImage, CGFloat)? {
        let side = (configuration._resolvedPointSize * 1.2 * scaleFactor(configuration._scale)).rounded()
        let scale = configuration.traitCollection.flatMap { $0.displayScale > 0 ? $0.displayScale : nil } ?? UIScreen._mainScale
        let key = "\(name)|\(side)|\(lineWidth(configuration._resolvedWeight))|\(scale)"
        cacheLock.lock()
        let hit = cache[key]
        cacheLock.unlock()
        if let hit { return hit }
        guard let rendered = render(drawing, side: side, scale: scale, weight: configuration._resolvedWeight) else { return nil }
        cacheLock.lock()
        if cache.count > 512 { cache.removeAll() }
        cache[key] = rendered
        cacheLock.unlock()
        return rendered
    }

    /// Renders the symbol in black (it's a template image) at the configuration's size and weight.
    static func render(_ drawing: Drawing, configuration: UIImage.SymbolConfiguration) -> (CGImage, CGFloat)? {
        let side = (configuration._resolvedPointSize * 1.2 * scaleFactor(configuration._scale)).rounded()
        let scale = configuration.traitCollection.flatMap { $0.displayScale > 0 ? $0.displayScale : nil } ?? UIScreen._mainScale
        return render(drawing, side: side, scale: scale, weight: configuration._resolvedWeight)
    }

    private static func render(_ drawing: Drawing, side: CGFloat, scale: CGFloat, weight: UIImage.SymbolWeight) -> (CGImage, CGFloat)? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { context in
            let ctx = context.cgContext
            ctx.scaleBy(x: side / 24, y: side / 24)
            var pen = _SymbolPen(ctx: ctx, lineWidth: lineWidth(weight))
            drawing(&pen)
        }
        guard let cg = image.cgImage else { return nil }
        return (cg, scale)
    }

    // MARK: Shapes

    static func star(_ p: inout _SymbolPen, fill: Bool) {
        var points: [CGPoint] = []
        for i in 0..<10 {
            let angle = -CGFloat.pi / 2 + CGFloat(i) * .pi / 5
            let r: CGFloat = i % 2 == 0 ? 9.5 : 4.2
            points.append(CGPoint(x: 12 + r * cos(angle), y: 12.8 + r * sin(angle)))
        }
        p.polygon(points, fill: fill)
    }

    static func heartPath() -> CGMutablePath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 12, y: 20))
        path.addCurve(to: CGPoint(x: 3, y: 9), control1: CGPoint(x: 7, y: 16.5), control2: CGPoint(x: 3, y: 13))
        path.addCurve(to: CGPoint(x: 12, y: 6.5), control1: CGPoint(x: 3, y: 4.5), control2: CGPoint(x: 9.5, y: 3.5))
        path.addCurve(to: CGPoint(x: 21, y: 9), control1: CGPoint(x: 14.5, y: 3.5), control2: CGPoint(x: 21, y: 4.5))
        path.addCurve(to: CGPoint(x: 12, y: 20), control1: CGPoint(x: 21, y: 13), control2: CGPoint(x: 17, y: 16.5))
        path.closeSubpath()
        return path
    }

    static func bellPath() -> CGMutablePath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 4.5, y: 17))
        path.addLine(to: CGPoint(x: 6.5, y: 14.5))
        path.addLine(to: CGPoint(x: 6.5, y: 10))
        path.addCurve(to: CGPoint(x: 17.5, y: 10), control1: CGPoint(x: 6.5, y: 3), control2: CGPoint(x: 17.5, y: 3))
        path.addLine(to: CGPoint(x: 17.5, y: 14.5))
        path.addLine(to: CGPoint(x: 19.5, y: 17))
        path.closeSubpath()
        return path
    }

    static func personPath(_ p: inout _SymbolPen, fill: Bool) {
        p.circle(CGPoint(x: 12, y: 7.5), 4, fill: fill)
        let body = CGMutablePath()
        body.move(to: CGPoint(x: 4, y: 20.5))
        body.addCurve(to: CGPoint(x: 20, y: 20.5), control1: CGPoint(x: 4, y: 11.5), control2: CGPoint(x: 20, y: 11.5))
        body.closeSubpath()
        fill ? p.fill(body) : p.stroke(body)
    }

    static func gear(_ p: inout _SymbolPen, fill: Bool) {
        let path = CGMutablePath()
        let teeth = 8
        for i in 0..<(teeth * 4) {
            let angle = CGFloat(i) * .pi * 2 / CGFloat(teeth * 4) - .pi / 2
            let r: CGFloat = (i % 4 == 0 || i % 4 == 1) ? 9.5 : 7.2
            let point = CGPoint(x: 12 + r * cos(angle), y: 12 + r * sin(angle))
            i == 0 ? path.move(to: point) : path.addLine(to: point)
        }
        path.closeSubpath()
        if fill {
            p.fill(path)
            p.clear { $0.fillCircle(CGPoint(x: 12, y: 12), 3) }
        } else {
            p.stroke(path)
            p.circle(CGPoint(x: 12, y: 12), 3, fill: false)
        }
    }

    static func circled(_ p: inout _SymbolPen, fill: Bool, _ detail: (inout _SymbolPen) -> Void) {
        if fill {
            p.circle(CGPoint(x: 12, y: 12), 9.5, fill: true)
            p.clear(detail)
        } else {
            p.circle(CGPoint(x: 12, y: 12), 9.5, fill: false)
            detail(&p)
        }
    }

    static func arrow(_ p: inout _SymbolPen, angle: CGFloat) {
        p.rotated(angle) { p in
            p.line([CGPoint(x: 19, y: 12), CGPoint(x: 5, y: 12)])
            p.line([CGPoint(x: 11, y: 6), CGPoint(x: 5, y: 12), CGPoint(x: 11, y: 18)])
        }
    }

    static func chevron(_ p: inout _SymbolPen, angle: CGFloat) {
        p.rotated(angle) { p in p.line([CGPoint(x: 15, y: 4.5), CGPoint(x: 8, y: 12), CGPoint(x: 15, y: 19.5)]) }
    }

    static func folderPath() -> CGMutablePath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 3, y: 6.5))
        path.addLine(to: CGPoint(x: 3, y: 18))
        path.addQuadCurve(to: CGPoint(x: 4.5, y: 19.5), control: CGPoint(x: 3, y: 19.5))
        path.addLine(to: CGPoint(x: 19.5, y: 19.5))
        path.addQuadCurve(to: CGPoint(x: 21, y: 18), control: CGPoint(x: 21, y: 19.5))
        path.addLine(to: CGPoint(x: 21, y: 9))
        path.addQuadCurve(to: CGPoint(x: 19.5, y: 7.5), control: CGPoint(x: 21, y: 7.5))
        path.addLine(to: CGPoint(x: 11.5, y: 7.5))
        path.addLine(to: CGPoint(x: 9.5, y: 5))
        path.addLine(to: CGPoint(x: 4.5, y: 5))
        path.addQuadCurve(to: CGPoint(x: 3, y: 6.5), control: CGPoint(x: 3, y: 5))
        path.closeSubpath()
        return path
    }

    static func docPath() -> CGMutablePath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 5.5, y: 2.5))
        path.addLine(to: CGPoint(x: 13.5, y: 2.5))
        path.addLine(to: CGPoint(x: 18.5, y: 7.5))
        path.addLine(to: CGPoint(x: 18.5, y: 21.5))
        path.addLine(to: CGPoint(x: 5.5, y: 21.5))
        path.closeSubpath()
        return path
    }

    static func lockBody(_ p: inout _SymbolPen, fill: Bool) {
        p.line([CGPoint(x: 8, y: 10.5), CGPoint(x: 8, y: 7.5)])
        p.arc(CGPoint(x: 12, y: 7.5), 4, from: .pi, to: 0)
        p.line([CGPoint(x: 16, y: 7.5), CGPoint(x: 16, y: 10.5)])
        p.roundedRect(CGRect(x: 5, y: 10.5, width: 14, height: 10.5), 2, fill: fill)
    }

    static func battery(_ p: inout _SymbolPen, level: CGFloat) {
        p.roundedRect(CGRect(x: 2, y: 7.5, width: 18, height: 9), 2.5, fill: false)
        p.fillRect(CGRect(x: 20.8, y: 10.3, width: 1.6, height: 3.4))
        if level > 0 { p.fillRect(CGRect(x: 4.2, y: 9.7, width: 13.6 * level, height: 4.6)) }
    }

    // MARK: The symbols

    static let table: [String: Drawing] = {
        var t: [String: Drawing] = [:]
        t["plus"] = { p in p.line([CGPoint(x: 12, y: 4.5), CGPoint(x: 12, y: 19.5)]); p.line([CGPoint(x: 4.5, y: 12), CGPoint(x: 19.5, y: 12)]) }
        t["minus"] = { p in p.line([CGPoint(x: 4.5, y: 12), CGPoint(x: 19.5, y: 12)]) }
        t["xmark"] = { p in p.line([CGPoint(x: 6, y: 6), CGPoint(x: 18, y: 18)]); p.line([CGPoint(x: 18, y: 6), CGPoint(x: 6, y: 18)]) }
        t["checkmark"] = { p in p.line([CGPoint(x: 4.5, y: 12.5), CGPoint(x: 9.5, y: 17.5), CGPoint(x: 19.5, y: 6)]) }
        t["chevron.left"] = { p in chevron(&p, angle: 0) }
        t["chevron.up"] = { p in chevron(&p, angle: .pi / 2) }
        t["chevron.right"] = { p in chevron(&p, angle: .pi) }
        t["chevron.down"] = { p in chevron(&p, angle: -.pi / 2) }
        t["chevron.up.chevron.down"] = { p in
            p.line([CGPoint(x: 7.5, y: 9.5), CGPoint(x: 12, y: 5), CGPoint(x: 16.5, y: 9.5)])
            p.line([CGPoint(x: 7.5, y: 14.5), CGPoint(x: 12, y: 19), CGPoint(x: 16.5, y: 14.5)])
        }
        t["arrow.left"] = { p in arrow(&p, angle: 0) }
        t["arrow.up"] = { p in arrow(&p, angle: .pi / 2) }
        t["arrow.right"] = { p in arrow(&p, angle: .pi) }
        t["arrow.down"] = { p in arrow(&p, angle: -.pi / 2) }
        t["arrow.clockwise"] = { p in
            p.arc(CGPoint(x: 12, y: 12.5), 7.5, from: -.pi / 2 + 0.35, to: -.pi / 2, clockwise: false)
            p.line([CGPoint(x: 9.5, y: 2), CGPoint(x: 12.6, y: 5), CGPoint(x: 9.5, y: 8)])
        }
        t["circle"] = { p in p.circle(CGPoint(x: 12, y: 12), 9.5, fill: false) }
        t["circle.fill"] = { p in p.circle(CGPoint(x: 12, y: 12), 9.5, fill: true) }
        t["square"] = { p in p.roundedRect(CGRect(x: 3.5, y: 3.5, width: 17, height: 17), 3.5, fill: false) }
        t["square.fill"] = { p in p.roundedRect(CGRect(x: 3.5, y: 3.5, width: 17, height: 17), 3.5, fill: true) }
        t["star"] = { p in star(&p, fill: false) }
        t["star.fill"] = { p in star(&p, fill: true) }
        t["heart"] = { p in p.stroke(heartPath()) }
        t["heart.fill"] = { p in p.fill(heartPath()) }
        t["magnifyingglass"] = { p in
            p.circle(CGPoint(x: 10.5, y: 10.5), 6.5, fill: false)
            p.line([CGPoint(x: 15.3, y: 15.3), CGPoint(x: 20.5, y: 20.5)])
        }
        t["house"] = { p in
            p.line([CGPoint(x: 2.5, y: 11.5), CGPoint(x: 12, y: 3.5), CGPoint(x: 21.5, y: 11.5)])
            p.line([CGPoint(x: 5.5, y: 9.5), CGPoint(x: 5.5, y: 20.5), CGPoint(x: 18.5, y: 20.5), CGPoint(x: 18.5, y: 9.5)])
            p.line([CGPoint(x: 10, y: 20.5), CGPoint(x: 10, y: 14.5), CGPoint(x: 14, y: 14.5), CGPoint(x: 14, y: 20.5)])
        }
        t["house.fill"] = { p in
            p.line([CGPoint(x: 2.5, y: 11.5), CGPoint(x: 12, y: 3.5), CGPoint(x: 21.5, y: 11.5)])
            p.polygon([CGPoint(x: 5.5, y: 9.5), CGPoint(x: 12, y: 4.5), CGPoint(x: 18.5, y: 9.5), CGPoint(x: 18.5, y: 21),
                       CGPoint(x: 14, y: 21), CGPoint(x: 14, y: 14.5), CGPoint(x: 10, y: 14.5), CGPoint(x: 10, y: 21), CGPoint(x: 5.5, y: 21)], fill: true)
        }
        t["person"] = { p in personPath(&p, fill: false) }
        t["person.fill"] = { p in personPath(&p, fill: true) }
        t["person.circle"] = { p in
            p.circle(CGPoint(x: 12, y: 12), 9.5, fill: false)
            p.circle(CGPoint(x: 12, y: 9.5), 3, fill: false)
            p.arc(CGPoint(x: 12, y: 20), 5.5, from: .pi * 1.15, to: .pi * 1.85)
        }
        t["gearshape"] = { p in gear(&p, fill: false) }
        t["gearshape.fill"] = { p in gear(&p, fill: true) }
        t["gear"] = { p in gear(&p, fill: false) }
        t["trash"] = { p in
            p.line([CGPoint(x: 3.5, y: 6), CGPoint(x: 20.5, y: 6)])
            p.line([CGPoint(x: 9, y: 6), CGPoint(x: 9, y: 3.5), CGPoint(x: 15, y: 3.5), CGPoint(x: 15, y: 6)])
            p.line([CGPoint(x: 5.5, y: 6), CGPoint(x: 6.5, y: 20.5), CGPoint(x: 17.5, y: 20.5), CGPoint(x: 18.5, y: 6)])
            p.line([CGPoint(x: 10, y: 10), CGPoint(x: 10, y: 17)])
            p.line([CGPoint(x: 14, y: 10), CGPoint(x: 14, y: 17)])
        }
        t["trash.fill"] = { p in
            p.line([CGPoint(x: 3.5, y: 6), CGPoint(x: 20.5, y: 6)])
            p.line([CGPoint(x: 9, y: 6), CGPoint(x: 9, y: 3.5), CGPoint(x: 15, y: 3.5), CGPoint(x: 15, y: 6)])
            p.polygon([CGPoint(x: 5.2, y: 6), CGPoint(x: 6.4, y: 21), CGPoint(x: 17.6, y: 21), CGPoint(x: 18.8, y: 6)], fill: true)
            p.clear { p in p.line([CGPoint(x: 10, y: 10), CGPoint(x: 10, y: 17)]); p.line([CGPoint(x: 14, y: 10), CGPoint(x: 14, y: 17)]) }
        }
        t["square.and.arrow.up"] = { p in
            p.line([CGPoint(x: 8.5, y: 9.5), CGPoint(x: 5, y: 9.5), CGPoint(x: 5, y: 21), CGPoint(x: 19, y: 21), CGPoint(x: 19, y: 9.5), CGPoint(x: 15.5, y: 9.5)])
            p.line([CGPoint(x: 12, y: 15), CGPoint(x: 12, y: 2.5)])
            p.line([CGPoint(x: 8, y: 6.5), CGPoint(x: 12, y: 2.5), CGPoint(x: 16, y: 6.5)])
        }
        t["bell"] = { p in
            p.stroke(bellPath())
            p.arc(CGPoint(x: 12, y: 18.5), 2.2, from: 0, to: .pi)
        }
        t["bell.fill"] = { p in
            p.fill(bellPath())
            p.fillCircle(CGPoint(x: 12, y: 19.5), 2.2)
        }
        t["info.circle"] = { p in circled(&p, fill: false) { p in p.fillCircle(CGPoint(x: 12, y: 7.5), 1.3); p.line([CGPoint(x: 12, y: 11), CGPoint(x: 12, y: 17)]) } }
        t["info.circle.fill"] = { p in circled(&p, fill: true) { p in p.fillCircle(CGPoint(x: 12, y: 7.5), 1.3); p.line([CGPoint(x: 12, y: 11), CGPoint(x: 12, y: 17)]) } }
        t["checkmark.circle"] = { p in circled(&p, fill: false) { p in p.line([CGPoint(x: 7.5, y: 12.5), CGPoint(x: 10.5, y: 15.5), CGPoint(x: 16.5, y: 8.5)]) } }
        t["checkmark.circle.fill"] = { p in circled(&p, fill: true) { p in p.line([CGPoint(x: 7.5, y: 12.5), CGPoint(x: 10.5, y: 15.5), CGPoint(x: 16.5, y: 8.5)]) } }
        t["xmark.circle"] = { p in circled(&p, fill: false) { p in p.line([CGPoint(x: 8.5, y: 8.5), CGPoint(x: 15.5, y: 15.5)]); p.line([CGPoint(x: 15.5, y: 8.5), CGPoint(x: 8.5, y: 15.5)]) } }
        t["xmark.circle.fill"] = { p in circled(&p, fill: true) { p in p.line([CGPoint(x: 8.5, y: 8.5), CGPoint(x: 15.5, y: 15.5)]); p.line([CGPoint(x: 15.5, y: 8.5), CGPoint(x: 8.5, y: 15.5)]) } }
        t["plus.circle"] = { p in circled(&p, fill: false) { p in p.line([CGPoint(x: 12, y: 7), CGPoint(x: 12, y: 17)]); p.line([CGPoint(x: 7, y: 12), CGPoint(x: 17, y: 12)]) } }
        t["plus.circle.fill"] = { p in circled(&p, fill: true) { p in p.line([CGPoint(x: 12, y: 7), CGPoint(x: 12, y: 17)]); p.line([CGPoint(x: 7, y: 12), CGPoint(x: 17, y: 12)]) } }
        t["minus.circle"] = { p in circled(&p, fill: false) { p in p.line([CGPoint(x: 7, y: 12), CGPoint(x: 17, y: 12)]) } }
        t["minus.circle.fill"] = { p in circled(&p, fill: true) { p in p.line([CGPoint(x: 7, y: 12), CGPoint(x: 17, y: 12)]) } }
        t["exclamationmark.circle"] = { p in circled(&p, fill: false) { p in p.line([CGPoint(x: 12, y: 6.5), CGPoint(x: 12, y: 13)]); p.fillCircle(CGPoint(x: 12, y: 16.8), 1.3) } }
        t["questionmark.circle"] = { p in
            circled(&p, fill: false) { p in
                p.arc(CGPoint(x: 12, y: 9.5), 3, from: .pi, to: .pi * 2.4)
                p.line([CGPoint(x: 12.9, y: 12.4), CGPoint(x: 12, y: 13.5), CGPoint(x: 12, y: 14)])
                p.fillCircle(CGPoint(x: 12, y: 17.3), 1.3)
            }
        }
        let triangle = [CGPoint(x: 12, y: 3), CGPoint(x: 21.5, y: 20), CGPoint(x: 2.5, y: 20)]
        t["exclamationmark.triangle"] = { p in
            p.polygon(triangle, fill: false)
            p.line([CGPoint(x: 12, y: 9), CGPoint(x: 12, y: 14)])
            p.fillCircle(CGPoint(x: 12, y: 17), 1.2)
        }
        t["exclamationmark.triangle.fill"] = { p in
            p.polygon(triangle, fill: true)
            p.clear { p in p.line([CGPoint(x: 12, y: 9), CGPoint(x: 12, y: 14)]); p.fillCircle(CGPoint(x: 12, y: 17), 1.2) }
        }
        t["ellipsis"] = { p in for x in [5.0, 12.0, 19.0] { p.fillCircle(CGPoint(x: x, y: 12), 1.8) } }
        t["ellipsis.circle"] = { p in circled(&p, fill: false) { p in for x in [7.5, 12.0, 16.5] { p.fillCircle(CGPoint(x: x, y: 12), 1.3) } } }
        t["pencil"] = { p in
            p.polygon([CGPoint(x: 15.5, y: 4.5), CGPoint(x: 19.5, y: 8.5), CGPoint(x: 8.5, y: 19.5), CGPoint(x: 3.5, y: 20.5), CGPoint(x: 4.5, y: 15.5)], fill: false)
            p.line([CGPoint(x: 13, y: 7), CGPoint(x: 17, y: 11)])
        }
        t["folder"] = { p in p.stroke(folderPath()); p.line([CGPoint(x: 3, y: 10), CGPoint(x: 21, y: 10)]) }
        t["folder.fill"] = { p in p.fill(folderPath()) }
        t["envelope"] = { p in
            p.roundedRect(CGRect(x: 2.5, y: 5, width: 19, height: 14), 2, fill: false)
            p.line([CGPoint(x: 3, y: 6), CGPoint(x: 12, y: 13), CGPoint(x: 21, y: 6)])
        }
        t["envelope.fill"] = { p in
            p.roundedRect(CGRect(x: 2.5, y: 5, width: 19, height: 14), 2, fill: true)
            p.clear { p in p.line([CGPoint(x: 3, y: 6), CGPoint(x: 12, y: 13), CGPoint(x: 21, y: 6)]) }
        }
        t["camera"] = { p in
            p.polygon([CGPoint(x: 2.5, y: 8), CGPoint(x: 7, y: 8), CGPoint(x: 9, y: 5), CGPoint(x: 15, y: 5), CGPoint(x: 17, y: 8),
                       CGPoint(x: 21.5, y: 8), CGPoint(x: 21.5, y: 19.5), CGPoint(x: 2.5, y: 19.5)], fill: false)
            p.circle(CGPoint(x: 12, y: 13.2), 3.6, fill: false)
        }
        t["camera.fill"] = { p in
            p.polygon([CGPoint(x: 2.5, y: 8), CGPoint(x: 7, y: 8), CGPoint(x: 9, y: 5), CGPoint(x: 15, y: 5), CGPoint(x: 17, y: 8),
                       CGPoint(x: 21.5, y: 8), CGPoint(x: 21.5, y: 19.5), CGPoint(x: 2.5, y: 19.5)], fill: true)
            p.clear { p in p.circle(CGPoint(x: 12, y: 13.2), 3.6, fill: false) }
        }
        t["photo"] = { p in
            p.roundedRect(CGRect(x: 2.5, y: 4, width: 19, height: 16), 2, fill: false)
            p.line([CGPoint(x: 3, y: 17.5), CGPoint(x: 9, y: 11.5), CGPoint(x: 14, y: 16.5), CGPoint(x: 16.5, y: 14), CGPoint(x: 21, y: 18.5)])
            p.fillCircle(CGPoint(x: 16, y: 8.5), 1.7)
        }
        t["play.fill"] = { p in p.polygon([CGPoint(x: 6.5, y: 4), CGPoint(x: 20, y: 12), CGPoint(x: 6.5, y: 20)], fill: true) }
        t["play"] = { p in p.polygon([CGPoint(x: 6.5, y: 4), CGPoint(x: 20, y: 12), CGPoint(x: 6.5, y: 20)], fill: false) }
        t["pause.fill"] = { p in p.fillRect(CGRect(x: 6, y: 4.5, width: 4, height: 15)); p.fillRect(CGRect(x: 14, y: 4.5, width: 4, height: 15)) }
        t["stop.fill"] = { p in p.roundedRect(CGRect(x: 5, y: 5, width: 14, height: 14), 2, fill: true) }
        t["backward.fill"] = { p in
            p.polygon([CGPoint(x: 12, y: 6), CGPoint(x: 2.5, y: 12), CGPoint(x: 12, y: 18)], fill: true)
            p.polygon([CGPoint(x: 21.5, y: 6), CGPoint(x: 12, y: 12), CGPoint(x: 21.5, y: 18)], fill: true)
        }
        t["forward.fill"] = { p in
            p.polygon([CGPoint(x: 2.5, y: 6), CGPoint(x: 12, y: 12), CGPoint(x: 2.5, y: 18)], fill: true)
            p.polygon([CGPoint(x: 12, y: 6), CGPoint(x: 21.5, y: 12), CGPoint(x: 12, y: 18)], fill: true)
        }
        t["line.3.horizontal"] = { p in for y in [6.0, 12.0, 18.0] { p.line([CGPoint(x: 3.5, y: y), CGPoint(x: 20.5, y: y)]) } }
        t["list.bullet"] = { p in
            for y in [6.0, 12.0, 18.0] {
                p.fillCircle(CGPoint(x: 4.5, y: y), 1.5)
                p.line([CGPoint(x: 9, y: y), CGPoint(x: 21, y: y)])
            }
        }
        t["square.grid.2x2"] = { p in
            for (x, y) in [(3.0, 3.0), (13.5, 3.0), (3.0, 13.5), (13.5, 13.5)] {
                p.roundedRect(CGRect(x: x, y: y, width: 7.5, height: 7.5), 1.5, fill: false)
            }
        }
        t["slider.horizontal.3"] = { p in
            for (y, x) in [(6.0, 15.0), (12.0, 8.0), (18.0, 13.0)] {
                p.line([CGPoint(x: 3, y: y), CGPoint(x: 21, y: y)])
                p.circle(CGPoint(x: x, y: y), 2.2, fill: true)
            }
        }
        t["lock"] = { p in lockBody(&p, fill: false) }
        t["lock.fill"] = { p in lockBody(&p, fill: true) }
        t["lock.open"] = { p in
            p.line([CGPoint(x: 16, y: 10.5), CGPoint(x: 16, y: 6.5)])
            p.arc(CGPoint(x: 20, y: 6.5), 4, from: .pi, to: 0)
            p.roundedRect(CGRect(x: 3, y: 10.5, width: 14, height: 10.5), 2, fill: false)
        }
        t["sun.max"] = { p in
            p.circle(CGPoint(x: 12, y: 12), 4.2, fill: false)
            for i in 0..<8 {
                let a = CGFloat(i) * .pi / 4
                p.line([CGPoint(x: 12 + 7 * cos(a), y: 12 + 7 * sin(a)), CGPoint(x: 12 + 9.8 * cos(a), y: 12 + 9.8 * sin(a))])
            }
        }
        t["sun.max.fill"] = { p in
            p.circle(CGPoint(x: 12, y: 12), 4.8, fill: true)
            for i in 0..<8 {
                let a = CGFloat(i) * .pi / 4
                p.line([CGPoint(x: 12 + 7 * cos(a), y: 12 + 7 * sin(a)), CGPoint(x: 12 + 9.8 * cos(a), y: 12 + 9.8 * sin(a))])
            }
        }
        let moon: (inout _SymbolPen, Bool) -> Void = { p, fill in
            let path = CGMutablePath()
            // The disc's long arc between the points where the cutting circle crosses it, then back along the
            // cutting circle's side that faces the disc's center: a crescent open to the upper right.
            path.addArc(center: CGPoint(x: 12, y: 12), radius: 9, startAngle: .pi * 0.06, endAngle: .pi * 1.494, clockwise: false)
            path.addArc(center: CGPoint(x: 16.5, y: 8.2), radius: 7, startAngle: -.pi * 0.733, endAngle: .pi * 0.287, clockwise: true)
            path.closeSubpath()
            fill ? p.fill(path) : p.stroke(path)
        }
        t["moon"] = { p in moon(&p, false) }
        t["moon.fill"] = { p in moon(&p, true) }
        t["globe"] = { p in
            p.circle(CGPoint(x: 12, y: 12), 9.5, fill: false)
            p.ellipse(CGRect(x: 7.8, y: 2.5, width: 8.4, height: 19), fill: false)
            p.line([CGPoint(x: 2.5, y: 12), CGPoint(x: 21.5, y: 12)])
            p.line([CGPoint(x: 12, y: 2.5), CGPoint(x: 12, y: 21.5)])
        }
        t["link"] = { p in
            p.rotated(-.pi / 4) { p in
                p.roundedRect(CGRect(x: 2.5, y: 8.5, width: 10.5, height: 7), 3.5, fill: false)
                p.roundedRect(CGRect(x: 11, y: 8.5, width: 10.5, height: 7), 3.5, fill: false)
            }
        }
        t["calendar"] = { p in
            p.roundedRect(CGRect(x: 3, y: 4.5, width: 18, height: 16.5), 2.5, fill: false)
            p.line([CGPoint(x: 3, y: 9.5), CGPoint(x: 21, y: 9.5)])
            p.line([CGPoint(x: 8, y: 2.5), CGPoint(x: 8, y: 6)])
            p.line([CGPoint(x: 16, y: 2.5), CGPoint(x: 16, y: 6)])
        }
        t["clock"] = { p in
            p.circle(CGPoint(x: 12, y: 12), 9.5, fill: false)
            p.line([CGPoint(x: 12, y: 6.5), CGPoint(x: 12, y: 12), CGPoint(x: 16, y: 14.5)])
        }
        t["doc"] = { p in p.stroke(docPath()); p.line([CGPoint(x: 13.5, y: 2.5), CGPoint(x: 13.5, y: 7.5), CGPoint(x: 18.5, y: 7.5)]) }
        t["doc.fill"] = { p in p.fill(docPath()); p.clear { p in p.line([CGPoint(x: 13.5, y: 2.5), CGPoint(x: 13.5, y: 7.5), CGPoint(x: 18.5, y: 7.5)]) } }
        t["doc.text"] = { p in
            p.stroke(docPath())
            p.line([CGPoint(x: 13.5, y: 2.5), CGPoint(x: 13.5, y: 7.5), CGPoint(x: 18.5, y: 7.5)])
            for y in [11.5, 14.5, 17.5] { p.line([CGPoint(x: 8.5, y: y), CGPoint(x: 15.5, y: y)]) }
        }
        let clipboard: (inout _SymbolPen) -> Void = { p in
            p.line([CGPoint(x: 8, y: 19.5), CGPoint(x: 3.5, y: 19.5), CGPoint(x: 3.5, y: 4.5), CGPoint(x: 6, y: 4.5)])
            p.line([CGPoint(x: 13, y: 4.5), CGPoint(x: 15.5, y: 4.5), CGPoint(x: 15.5, y: 7)])
            p.roundedRect(CGRect(x: 6.5, y: 2.5, width: 6, height: 4), 1, fill: false)
            p.roundedRect(CGRect(x: 10, y: 9.5, width: 10.5, height: 12), 1.5, fill: false)
        }
        t["doc.on.clipboard"] = { p in clipboard(&p) }
        t["arrow.right.doc.on.clipboard"] = { p in
            clipboard(&p)
            p.line([CGPoint(x: 12.5, y: 15.5), CGPoint(x: 18, y: 15.5)])
            p.line([CGPoint(x: 15.8, y: 13.3), CGPoint(x: 18, y: 15.5), CGPoint(x: 15.8, y: 17.7)])
        }
        let leaf = CGMutablePath()
        leaf.move(to: CGPoint(x: 5.5, y: 17))
        leaf.addCurve(to: CGPoint(x: 20.5, y: 4), control1: CGPoint(x: 2, y: 7), control2: CGPoint(x: 13, y: 6.5))
        leaf.addCurve(to: CGPoint(x: 5.5, y: 17), control1: CGPoint(x: 23, y: 16), control2: CGPoint(x: 13.5, y: 21.5))
        leaf.closeSubpath()
        t["leaf"] = { p in
            p.stroke(leaf)
            p.line([CGPoint(x: 3, y: 21), CGPoint(x: 5.5, y: 17), CGPoint(x: 14.5, y: 11)])
        }
        t["leaf.fill"] = { p in
            p.fill(leaf)
            p.clear { p in p.line([CGPoint(x: 5.5, y: 17), CGPoint(x: 14.5, y: 11)]) }
            p.line([CGPoint(x: 3, y: 21), CGPoint(x: 5.5, y: 17)])
        }
        let bookmark = [CGPoint(x: 6, y: 3), CGPoint(x: 18, y: 3), CGPoint(x: 18, y: 21), CGPoint(x: 12, y: 16), CGPoint(x: 6, y: 21)]
        t["bookmark"] = { p in p.polygon(bookmark, fill: false) }
        t["bookmark.fill"] = { p in p.polygon(bookmark, fill: true) }
        t["cart"] = { p in
            p.line([CGPoint(x: 2, y: 4), CGPoint(x: 5, y: 4), CGPoint(x: 7.5, y: 15.5), CGPoint(x: 18.5, y: 15.5), CGPoint(x: 20.5, y: 7.5), CGPoint(x: 6, y: 7.5)])
            p.fillCircle(CGPoint(x: 9, y: 19.5), 1.6)
            p.fillCircle(CGPoint(x: 17, y: 19.5), 1.6)
        }
        let location = [CGPoint(x: 20.5, y: 3.5), CGPoint(x: 13, y: 20.5), CGPoint(x: 11, y: 13), CGPoint(x: 3.5, y: 11)]
        t["location"] = { p in p.polygon(location, fill: false) }
        t["location.fill"] = { p in p.polygon(location, fill: true) }
        t["mappin"] = { p in
            p.circle(CGPoint(x: 12, y: 7), 4.5, fill: false)
            p.line([CGPoint(x: 12, y: 11.5), CGPoint(x: 12, y: 21.5)])
        }
        t["wifi"] = { p in
            p.arc(CGPoint(x: 12, y: 19), 15, from: -.pi * 0.75, to: -.pi * 0.25)
            p.arc(CGPoint(x: 12, y: 19), 10, from: -.pi * 0.75, to: -.pi * 0.25)
            p.arc(CGPoint(x: 12, y: 19), 5, from: -.pi * 0.75, to: -.pi * 0.25)
            p.fillCircle(CGPoint(x: 12, y: 19), 1.5)
        }
        t["battery.100"] = { p in battery(&p, level: 1) }
        t["battery.75"] = { p in battery(&p, level: 0.75) }
        t["battery.50"] = { p in battery(&p, level: 0.5) }
        t["battery.25"] = { p in battery(&p, level: 0.25) }
        t["battery.0"] = { p in battery(&p, level: 0) }
        let bolt = [CGPoint(x: 13.5, y: 2), CGPoint(x: 4.5, y: 13.5), CGPoint(x: 11.5, y: 13.5), CGPoint(x: 10.5, y: 22),
                    CGPoint(x: 19.5, y: 10.5), CGPoint(x: 12.5, y: 10.5)]
        t["bolt"] = { p in p.polygon(bolt, fill: false) }
        t["bolt.fill"] = { p in p.polygon(bolt, fill: true) }
        let eye: (inout _SymbolPen) -> Void = { p in
            let path = CGMutablePath()
            path.move(to: CGPoint(x: 1.5, y: 12))
            path.addQuadCurve(to: CGPoint(x: 22.5, y: 12), control: CGPoint(x: 12, y: -1))
            path.addQuadCurve(to: CGPoint(x: 1.5, y: 12), control: CGPoint(x: 12, y: 25))
            path.closeSubpath()
            p.stroke(path)
            p.circle(CGPoint(x: 12, y: 12), 3.5, fill: false)
        }
        t["eye"] = { p in eye(&p) }
        t["eye.slash"] = { p in eye(&p); p.line([CGPoint(x: 3.5, y: 3.5), CGPoint(x: 20.5, y: 20.5)]) }
        let plane = [CGPoint(x: 21.5, y: 2.5), CGPoint(x: 14.5, y: 21.5), CGPoint(x: 11, y: 13), CGPoint(x: 2.5, y: 9.5)]
        t["paperplane"] = { p in p.polygon(plane, fill: false); p.line([CGPoint(x: 11, y: 13), CGPoint(x: 21.5, y: 2.5)]) }
        t["paperplane.fill"] = { p in p.polygon(plane, fill: true) }
        t["tray"] = { p in
            p.polygon([CGPoint(x: 6, y: 4.5), CGPoint(x: 18, y: 4.5), CGPoint(x: 21, y: 13), CGPoint(x: 21, y: 19.5), CGPoint(x: 3, y: 19.5), CGPoint(x: 3, y: 13)], fill: false)
            p.line([CGPoint(x: 3, y: 13), CGPoint(x: 8.5, y: 13), CGPoint(x: 9.5, y: 15.5), CGPoint(x: 14.5, y: 15.5), CGPoint(x: 15.5, y: 13), CGPoint(x: 21, y: 13)])
        }
        t["iphone"] = { p in
            p.roundedRect(CGRect(x: 6.5, y: 2, width: 11, height: 20), 2.5, fill: false)
            p.line([CGPoint(x: 10.5, y: 4.5), CGPoint(x: 13.5, y: 4.5)])
        }
        t["display"] = { p in
            p.roundedRect(CGRect(x: 2, y: 3.5, width: 20, height: 13.5), 1.5, fill: false)
            p.line([CGPoint(x: 12, y: 17), CGPoint(x: 12, y: 20.5)])
            p.line([CGPoint(x: 7.5, y: 20.5), CGPoint(x: 16.5, y: 20.5)])
        }
        t["speaker.wave.2"] = { p in
            p.polygon([CGPoint(x: 3, y: 9), CGPoint(x: 7, y: 9), CGPoint(x: 12, y: 4.5), CGPoint(x: 12, y: 19.5), CGPoint(x: 7, y: 15), CGPoint(x: 3, y: 15)], fill: false)
            p.arc(CGPoint(x: 13, y: 12), 3.5, from: -.pi * 0.35, to: .pi * 0.35)
            p.arc(CGPoint(x: 13, y: 12), 7.5, from: -.pi * 0.35, to: .pi * 0.35)
        }
        t["square.and.pencil"] = { p in
            p.line([CGPoint(x: 11, y: 4), CGPoint(x: 4.5, y: 4), CGPoint(x: 4.5, y: 19.5), CGPoint(x: 20, y: 19.5), CGPoint(x: 20, y: 13)])
            p.polygon([CGPoint(x: 18, y: 2.8), CGPoint(x: 21.2, y: 6), CGPoint(x: 12.5, y: 14.7), CGPoint(x: 8.5, y: 15.5), CGPoint(x: 9.3, y: 11.5)], fill: false)
        }
        // Tools, cards and gifts.
        let hammer: (inout _SymbolPen, Bool) -> Void = { p, fill in
            p.rotated(-.pi / 4) { p in
                // The head, with a claw at the back, and the handle from its middle down.
                let head = CGMutablePath()
                head.move(to: CGPoint(x: 6, y: 4))
                head.addLine(to: CGPoint(x: 18.5, y: 4))
                head.addLine(to: CGPoint(x: 18.5, y: 9.5))
                head.addLine(to: CGPoint(x: 6, y: 9.5))
                head.addQuadCurve(to: CGPoint(x: 3.5, y: 4), control: CGPoint(x: 3.5, y: 9))
                head.closeSubpath()
                fill ? p.fill(head) : p.stroke(head)
                p.roundedRect(CGRect(x: 10.5, y: 9.5, width: 3, height: 12.5), 1.5, fill: fill)
            }
        }
        t["hammer"] = { p in hammer(&p, false) }
        t["hammer.fill"] = { p in hammer(&p, true) }
        let card = CGRect(x: 2, y: 5, width: 20, height: 14)
        t["creditcard"] = { p in
            p.roundedRect(card, 2.5, fill: false)
            p.line([CGPoint(x: 2, y: 9.5), CGPoint(x: 22, y: 9.5)])
            p.line([CGPoint(x: 5.5, y: 15), CGPoint(x: 9.5, y: 15)])
        }
        t["creditcard.fill"] = { p in
            p.roundedRect(card, 2.5, fill: true)
            p.clear { p in
                p.fillRect(CGRect(x: 2, y: 8.6, width: 20, height: 1.8))
                p.line([CGPoint(x: 5.5, y: 15), CGPoint(x: 9.5, y: 15)])
            }
        }
        // A bow of two loops where the ribbons cross.
        let bow: (inout _SymbolPen, CGPoint) -> Void = { p, knot in
            let loops = CGMutablePath()
            loops.move(to: knot)
            loops.addCurve(to: knot, control1: CGPoint(x: knot.x - 5, y: knot.y - 5), control2: CGPoint(x: knot.x - 5.5, y: knot.y + 0.5))
            loops.move(to: knot)
            loops.addCurve(to: knot, control1: CGPoint(x: knot.x + 5, y: knot.y - 5), control2: CGPoint(x: knot.x + 5.5, y: knot.y + 0.5))
            p.stroke(loops)
        }
        t["giftcard"] = { p in
            p.roundedRect(card, 2.5, fill: false)
            p.line([CGPoint(x: 8.5, y: 5), CGPoint(x: 8.5, y: 19)])
            p.line([CGPoint(x: 2, y: 12), CGPoint(x: 22, y: 12)])
            bow(&p, CGPoint(x: 8.5, y: 12))
        }
        t["giftcard.fill"] = { p in
            p.roundedRect(card, 2.5, fill: true)
            p.clear { p in
                p.line([CGPoint(x: 8.5, y: 5), CGPoint(x: 8.5, y: 19)])
                p.line([CGPoint(x: 2, y: 12), CGPoint(x: 22, y: 12)])
                bow(&p, CGPoint(x: 8.5, y: 12))
            }
        }
        let gift: (inout _SymbolPen, Bool) -> Void = { p, fill in
            p.roundedRect(CGRect(x: 4, y: 11.5, width: 16, height: 9.5), 1.5, fill: fill)
            p.roundedRect(CGRect(x: 2.5, y: 7.5, width: 19, height: 4), 1.5, fill: fill)
            if fill {
                p.clear { p in p.line([CGPoint(x: 12, y: 7.5), CGPoint(x: 12, y: 21)]) }
            } else {
                p.line([CGPoint(x: 12, y: 7.5), CGPoint(x: 12, y: 21)])
            }
            bow(&p, CGPoint(x: 12, y: 7.5))
        }
        t["gift"] = { p in gift(&p, false) }
        t["gift.fill"] = { p in gift(&p, true) }
        t["hourglass"] = { p in
            p.line([CGPoint(x: 5.5, y: 2.5), CGPoint(x: 18.5, y: 2.5)])
            p.line([CGPoint(x: 5.5, y: 21.5), CGPoint(x: 18.5, y: 21.5)])
            let glass = CGMutablePath()
            glass.move(to: CGPoint(x: 7.5, y: 2.5))
            glass.addCurve(to: CGPoint(x: 12, y: 12), control1: CGPoint(x: 7.5, y: 8), control2: CGPoint(x: 12, y: 9))
            glass.addCurve(to: CGPoint(x: 7.5, y: 21.5), control1: CGPoint(x: 12, y: 15), control2: CGPoint(x: 7.5, y: 16))
            glass.move(to: CGPoint(x: 16.5, y: 2.5))
            glass.addCurve(to: CGPoint(x: 12, y: 12), control1: CGPoint(x: 16.5, y: 8), control2: CGPoint(x: 12, y: 9))
            glass.addCurve(to: CGPoint(x: 16.5, y: 21.5), control1: CGPoint(x: 12, y: 15), control2: CGPoint(x: 16.5, y: 16))
            p.stroke(glass)
        }
        let pin: (inout _SymbolPen, Bool) -> Void = { p, fill in
            p.polygon([CGPoint(x: 8, y: 2.5), CGPoint(x: 16, y: 2.5), CGPoint(x: 14.5, y: 5), CGPoint(x: 14.5, y: 9.5),
                       CGPoint(x: 17.5, y: 13.5), CGPoint(x: 6.5, y: 13.5), CGPoint(x: 9.5, y: 9.5), CGPoint(x: 9.5, y: 5)], fill: fill)
            p.line([CGPoint(x: 12, y: 13.5), CGPoint(x: 12, y: 21.5)])
        }
        t["pin"] = { p in pin(&p, false) }
        t["pin.fill"] = { p in pin(&p, true) }
        t["doc.on.doc"] = { p in
            p.roundedRect(CGRect(x: 8.5, y: 2.5, width: 12, height: 15), 2, fill: false)
            p.clear { p in p.roundedRect(CGRect(x: 3.5, y: 6.5, width: 12, height: 15), 2, fill: true) }
            p.roundedRect(CGRect(x: 3.5, y: 6.5, width: 12, height: 15), 2, fill: false)
        }
        t["delete.left"] = { p in
            p.polygon([CGPoint(x: 2, y: 12), CGPoint(x: 8, y: 5), CGPoint(x: 21.5, y: 5), CGPoint(x: 21.5, y: 19), CGPoint(x: 8, y: 19)], fill: false)
            p.line([CGPoint(x: 11.5, y: 9.5), CGPoint(x: 16.5, y: 14.5)])
            p.line([CGPoint(x: 16.5, y: 9.5), CGPoint(x: 11.5, y: 14.5)])
        }
        t["chevron.right.circle"] = { p in circled(&p, fill: false) { p in p.line([CGPoint(x: 10.5, y: 7.5), CGPoint(x: 15, y: 12), CGPoint(x: 10.5, y: 16.5)]) } }
        t["chevron.right.circle.fill"] = { p in circled(&p, fill: true) { p in p.line([CGPoint(x: 10.5, y: 7.5), CGPoint(x: 15, y: 12), CGPoint(x: 10.5, y: 16.5)]) } }
        t["arrow.uturn.backward"] = { p in
            let path = CGMutablePath()
            path.move(to: CGPoint(x: 19.5, y: 20))
            path.addLine(to: CGPoint(x: 19.5, y: 12.5))
            path.addQuadCurve(to: CGPoint(x: 13.5, y: 6.5), control: CGPoint(x: 19.5, y: 6.5))
            path.addLine(to: CGPoint(x: 4.5, y: 6.5))
            p.stroke(path)
            p.line([CGPoint(x: 9, y: 2), CGPoint(x: 4.5, y: 6.5), CGPoint(x: 9, y: 11)])
        }
        t["arrow.down.left.and.arrow.up.right"] = { p in
            p.line([CGPoint(x: 4.5, y: 19.5), CGPoint(x: 19.5, y: 4.5)])
            p.line([CGPoint(x: 4.5, y: 12.5), CGPoint(x: 4.5, y: 19.5), CGPoint(x: 11.5, y: 19.5)])
            p.line([CGPoint(x: 12.5, y: 4.5), CGPoint(x: 19.5, y: 4.5), CGPoint(x: 19.5, y: 11.5)])
        }
        // Names iOS gives the same symbol: the layout-direction names (drawn left to right) and the newer names.
        t["chevron.forward"] = t["chevron.right"]
        t["chevron.backward"] = t["chevron.left"]
        t["x.circle"] = t["xmark.circle"]
        t["x.circle.fill"] = t["xmark.circle.fill"]
        t["document.on.clipboard"] = t["doc.on.clipboard"]
        return t
    }()
}

/// Draws a symbol's strokes and fills on the 24-unit grid.
struct _SymbolPen {
    let ctx: CGContext
    let lineWidth: CGFloat

    private func prepareStroke() {
        ctx.setLineWidth(lineWidth)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
    }

    func stroke(_ path: CGPath) {
        prepareStroke()
        ctx.beginPath()
        ctx.addPath(path)
        ctx.strokePath()
    }

    func fill(_ path: CGPath) {
        ctx.beginPath()
        ctx.addPath(path)
        ctx.fillPath()
        // A thin stroke too, so filled shapes are as heavy as the weight asks.
        stroke(path)
    }

    func line(_ points: [CGPoint]) {
        let path = CGMutablePath()
        path.addLines(between: points)
        stroke(path)
    }

    func polygon(_ points: [CGPoint], fill: Bool) {
        let path = CGMutablePath()
        path.addLines(between: points)
        path.closeSubpath()
        fill ? self.fill(path) : stroke(path)
    }

    func circle(_ center: CGPoint, _ radius: CGFloat, fill: Bool) {
        ellipse(CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2), fill: fill)
    }

    func ellipse(_ rect: CGRect, fill: Bool) {
        let path = CGMutablePath()
        path.addEllipse(in: rect)
        fill ? self.fill(path) : stroke(path)
    }

    /// A solid dot, whatever the weight.
    func fillCircle(_ center: CGPoint, _ radius: CGFloat) {
        let r = radius + (lineWidth - 1.75) * 0.3
        ctx.beginPath()
        ctx.addEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
        ctx.fillPath()
    }

    func fillRect(_ rect: CGRect) {
        ctx.fill(rect)
    }

    func roundedRect(_ rect: CGRect, _ radius: CGFloat, fill: Bool) {
        let path = CGMutablePath()
        path.addRoundedRect(in: rect, cornerWidth: radius, cornerHeight: radius)
        fill ? self.fill(path) : stroke(path)
    }

    func arc(_ center: CGPoint, _ radius: CGFloat, from start: CGFloat, to end: CGFloat, clockwise: Bool = false) {
        let path = CGMutablePath()
        path.addArc(center: center, radius: radius, startAngle: start, endAngle: end, clockwise: clockwise)
        stroke(path)
    }

    /// Cuts what `body` draws out of what's there (the details of `.fill` symbols).
    func clear(_ body: (inout _SymbolPen) -> Void) {
        ctx.saveGState()
        ctx.setBlendMode(.clear)
        var copy = self
        body(&copy)
        ctx.restoreGState()
    }

    /// Draws `body` rotated about the grid's center.
    func rotated(_ angle: CGFloat, _ body: (inout _SymbolPen) -> Void) {
        ctx.saveGState()
        ctx.translateBy(x: 12, y: 12)
        ctx.rotate(by: angle)
        ctx.translateBy(x: -12, y: -12)
        var copy = self
        body(&copy)
        ctx.restoreGState()
    }
}

// MARK: - Configurations

extension UIImage {
    /// The traits (and locale) an image was made for.
    open class Configuration: NSObject, NSCopying {
        var _traitCollection: UITraitCollection?
        var _locale: Locale?

        public required override init() { super.init() }

        public required init?(coder: NSCoder) { super.init() }

        public convenience init(traitCollection: UITraitCollection?) {
            self.init()
            _traitCollection = traitCollection
        }

        public convenience init(locale: Locale?) {
            self.init()
            _locale = locale
        }

        open var traitCollection: UITraitCollection? { _traitCollection }
        open var locale: Locale? { _locale }

        open func copy(with zone: NSZone? = nil) -> Any {
            let copy = Configuration()
            copy._traitCollection = _traitCollection
            copy._locale = _locale
            return copy
        }

        func _copySelf() -> Self {
            // `copy(with:)` makes the same class (subclasses override it).
            copy(with: nil) as! Self
        }

        @discardableResult open func withTraitCollection(_ traitCollection: UITraitCollection?) -> Self {
            let copy = _copySelf()
            copy._traitCollection = traitCollection
            return copy
        }

        @discardableResult open func withLocale(_ locale: Locale?) -> Self {
            let copy = _copySelf()
            copy._locale = locale
            return copy
        }

        /// This configuration with what the other one specifies on top.
        @discardableResult open func applying(_ otherConfiguration: UIImage.Configuration?) -> Self {
            let copy = _copySelf()
            guard let other = otherConfiguration else { return copy }
            if let traits = other._traitCollection {
                copy._traitCollection = copy._traitCollection.map { UITraitCollection(traitsFrom: [$0, traits]) } ?? traits
            }
            if let locale = other._locale { copy._locale = locale }
            copy._apply(other)
            return copy
        }

        func _apply(_ other: UIImage.Configuration) {}

        open override func isEqual(_ object: Any?) -> Bool {
            guard let other = object as? Configuration, type(of: other) == type(of: self) else { return false }
            return other._traitCollection == _traitCollection && other._locale == _locale
        }

        open override var hash: Int { _locale?.hashValue ?? 0 }
    }

    /// Size, weight, scale and colors for symbol images.
    open class SymbolConfiguration: UIImage.Configuration {
        var _pointSize: CGFloat = 0
        var _weight: UIImage.SymbolWeight = .unspecified
        var _scale: UIImage.SymbolScale = .unspecified
        var _textStyle: UIFont.TextStyle?
        var _font: UIFont?
        var _hierarchicalColor: UIColor?
        var _paletteColors: [UIColor]?
        var _prefersMulticolor = false
        var _colorRenderingMode: UIImage.SymbolColorRenderingMode = .automatic
        var _variableValueMode: UIImage.SymbolVariableValueMode = .automatic

        public required init() { super.init() }
        public required init?(coder: NSCoder) { super.init(coder: coder) }

        public convenience init(pointSize: CGFloat) { self.init(); _pointSize = pointSize }
        public convenience init(pointSize: CGFloat, weight: UIImage.SymbolWeight) { self.init(); _pointSize = pointSize; _weight = weight }
        public convenience init(pointSize: CGFloat, weight: UIImage.SymbolWeight, scale: UIImage.SymbolScale) {
            self.init(); _pointSize = pointSize; _weight = weight; _scale = scale
        }
        public convenience init(weight: UIImage.SymbolWeight) { self.init(); _weight = weight }
        public convenience init(scale: UIImage.SymbolScale) { self.init(); _scale = scale }
        public convenience init(textStyle: UIFont.TextStyle) { self.init(); _textStyle = textStyle }
        public convenience init(textStyle: UIFont.TextStyle, scale: UIImage.SymbolScale) { self.init(); _textStyle = textStyle; _scale = scale }
        public convenience init(font: UIFont) { self.init(); _font = font }
        public convenience init(font: UIFont, scale: UIImage.SymbolScale) { self.init(); _font = font; _scale = scale }
        /// Kept, but symbols draw in one color here.
        public convenience init(hierarchicalColor: UIColor) { self.init(); _hierarchicalColor = hierarchicalColor }
        /// Kept, but symbols draw in one color here.
        public convenience init(paletteColors: [UIColor]) { self.init(); _paletteColors = paletteColors }
        public convenience init(colorRenderingMode mode: UIImage.SymbolColorRenderingMode) { self.init(); _colorRenderingMode = mode }
        public convenience init(variableValueMode: UIImage.SymbolVariableValueMode) { self.init(); _variableValueMode = variableValueMode }

        open class var unspecified: UIImage.SymbolConfiguration { SymbolConfiguration() }

        @discardableResult open class func preferringMulticolor() -> Self {
            let configuration = self.init()
            configuration._prefersMulticolor = true
            return configuration
        }

        @discardableResult open class func preferringMonochrome() -> Self { self.init() }

        open override func copy(with zone: NSZone? = nil) -> Any {
            let copy = type(of: self).init()
            copy._traitCollection = _traitCollection
            copy._locale = _locale
            copy._pointSize = _pointSize
            copy._weight = _weight
            copy._scale = _scale
            copy._textStyle = _textStyle
            copy._font = _font
            copy._hierarchicalColor = _hierarchicalColor
            copy._paletteColors = _paletteColors
            copy._prefersMulticolor = _prefersMulticolor
            copy._colorRenderingMode = _colorRenderingMode
            copy._variableValueMode = _variableValueMode
            return copy
        }

        override func _apply(_ other: UIImage.Configuration) {
            guard let other = other as? SymbolConfiguration else { return }
            // Size: a point size, text style or font replaces the others.
            if other._pointSize > 0 || other._textStyle != nil || other._font != nil {
                _pointSize = other._pointSize
                _textStyle = other._textStyle
                _font = other._font
            }
            if other._weight != .unspecified { _weight = other._weight }
            if other._scale != .unspecified { _scale = other._scale }
            if let color = other._hierarchicalColor { _hierarchicalColor = color; _paletteColors = nil }
            if let colors = other._paletteColors { _paletteColors = colors; _hierarchicalColor = nil }
            if other._prefersMulticolor { _prefersMulticolor = true }
            if other._colorRenderingMode != .automatic { _colorRenderingMode = other._colorRenderingMode }
            if other._variableValueMode != .automatic { _variableValueMode = other._variableValueMode }
        }

        @discardableResult open func configurationWithoutPointSizeAndWeight() -> Self {
            let copy = _copySelf()
            copy._pointSize = 0
            copy._weight = .unspecified
            copy._font = nil
            copy._textStyle = nil
            return copy
        }

        @discardableResult open func configurationWithoutScale() -> Self {
            let copy = _copySelf(); copy._scale = .unspecified; return copy
        }

        @discardableResult open func configurationWithoutTextStyle() -> Self {
            let copy = _copySelf(); copy._textStyle = nil; return copy
        }

        @discardableResult open func configurationWithoutWeight() -> Self {
            let copy = _copySelf(); copy._weight = .unspecified; return copy
        }

        @discardableResult open func isEqual(to otherConfiguration: UIImage.SymbolConfiguration?) -> Bool {
            guard let other = otherConfiguration else { return false }
            return isEqual(other)
        }

        open override func isEqual(_ object: Any?) -> Bool {
            guard let other = object as? SymbolConfiguration, super.isEqual(object) else { return false }
            return other._pointSize == _pointSize && other._weight == _weight && other._scale == _scale
                && other._textStyle == _textStyle && other._font == _font && other._prefersMulticolor == _prefersMulticolor
                && other._colorRenderingMode == _colorRenderingMode && other._variableValueMode == _variableValueMode
        }

        open override var hash: Int {
            var h = Hasher()
            h.combine(_pointSize); h.combine(_weight); h.combine(_scale); h.combine(_textStyle?.rawValue)
            return h.finalize()
        }

        /// The point size it comes to: the point size, else the font's, else the text style's (body by default).
        var _resolvedPointSize: CGFloat {
            if _pointSize > 0 { return _pointSize }
            if let font = _font { return font.pointSize }
            return UIFont.preferredFont(forTextStyle: _textStyle ?? .body, compatibleWith: _traitCollection).pointSize
        }

        var _resolvedWeight: UIImage.SymbolWeight {
            if _weight != .unspecified { return _weight }
            if let font = _font { return UIImage.SymbolWeight(_fontWeight: font._uiWeight) }
            if _textStyle == .headline { return .semibold }
            return .regular
        }
    }
}

extension UIImage.SymbolWeight {
    public func fontWeight() -> UIFont.Weight {
        switch self {
        case .ultraLight: return .ultraLight
        case .thin: return .thin
        case .light: return .light
        case .unspecified, .regular: return .regular
        case .medium: return .medium
        case .semibold: return .semibold
        case .bold: return .bold
        case .heavy: return .heavy
        case .black: return .black
        }
    }

    init(_fontWeight weight: UIFont.Weight) {
        let all: [UIImage.SymbolWeight] = [.ultraLight, .thin, .light, .regular, .medium, .semibold, .bold, .heavy, .black]
        self = all.min { abs($0.fontWeight().rawValue - weight.rawValue) < abs($1.fontWeight().rawValue - weight.rawValue) } ?? .regular
    }
}

// MARK: - Image assets

/// Variants of one image for different traits, such as light and dark appearance: the image a view shows is the
/// one matching its traits.
open class UIImageAsset: NSObject {
    /// Locked, as drawing reads them on any thread.
    var _entries: [(traits: UITraitCollection, image: UIImage)] {
        get { _entriesBox.value }
        set { _entriesBox.value = newValue }
    }
    private let _entriesBox = _Locked<[(traits: UITraitCollection, image: UIImage)]>([])

    public override init() { super.init() }
    public required init?(coder: NSCoder) { super.init() }

    open func register(_ image: UIImage, with traitCollection: UITraitCollection) {
        // The stored image doesn't point back at the asset (that would be a retain cycle); the images
        // `image(with:)` hands out do.
        let registered = image._copy()
        registered._asset = nil
        registered._configuration = UIImage.Configuration(traitCollection: traitCollection)
        _entriesBox.withLock {
            $0.removeAll { $0.traits == traitCollection }
            $0.append((traitCollection, registered))
        }
    }

    open func register(_ image: UIImage, with configuration: UIImage.Configuration) {
        register(image, with: configuration.traitCollection ?? UITraitCollection())
    }

    open func unregister(imageWith traitCollection: UITraitCollection) {
        _entriesBox.withLock { $0.removeAll { $0.traits == traitCollection } }
    }

    open func unregisterImage(with configuration: UIImage.Configuration) {
        unregister(imageWith: configuration.traitCollection ?? UITraitCollection())
    }

    /// The registered image whose traits all match and are the most specific; else the one with the fewest
    /// traits.
    @discardableResult open func image(with traitCollection: UITraitCollection) -> UIImage {
        var best: (score: Int, image: UIImage)?
        let entries = _entries
        for entry in entries where traitCollection.containsTraits(in: entry.traits) {
            let score = Self._specifiedCount(entry.traits)
            if best == nil || score > best!.score { best = (score, entry.image) }
        }
        guard let found = best?.image ?? entries.min(by: { Self._specifiedCount($0.traits) < Self._specifiedCount($1.traits) })?.image
        else { return UIImage() }
        let image = found._copy()
        image._asset = self
        return image
    }

    @discardableResult open func image(with configuration: UIImage.Configuration) -> UIImage {
        image(with: configuration.traitCollection ?? UITraitCollection.current)
    }

    static func _specifiedCount(_ traits: UITraitCollection) -> Int {
        var count = 0
        if traits.userInterfaceStyle != .unspecified { count += 1 }
        if traits.displayScale != 0 { count += 1 }
        if traits.userInterfaceIdiom != .unspecified { count += 1 }
        if traits.horizontalSizeClass != .unspecified { count += 1 }
        if traits.verticalSizeClass != .unspecified { count += 1 }
        if traits.layoutDirection != .unspecified { count += 1 }
        if traits.accessibilityContrast != .unspecified { count += 1 }
        if traits.legibilityWeight != .unspecified { count += 1 }
        return count
    }

    // MARK: @generated stubs begin UIImageAsset
    // MARK: @generated stubs end
}

// MARK: - PNG

/// A small PNG encoder (stored deflate blocks, so files aren't compressed), for when the system has none.
enum _PNGEncoder {
    static func encode(_ image: CGImage) -> Data {
        let width = image.width, height = image.height
        let pixels = image.bitmap.pixels
        // Rows with filter byte 0, un-premultiplied RGBA.
        var raw = [UInt8]()
        raw.reserveCapacity((width * 4 + 1) * height)
        for y in 0..<height {
            raw.append(0)
            for x in 0..<width {
                let i = (y * width + x) * 4
                let a = pixels[i + 3]
                if a == 0 {
                    raw.append(contentsOf: [0, 0, 0, 0])
                } else if a == 255 {
                    raw.append(contentsOf: pixels[i..<(i + 4)])
                } else {
                    let scale = 255 / Double(a)
                    for c in 0..<3 { raw.append(UInt8(min(255, (Double(pixels[i + c]) * scale).rounded()))) }
                    raw.append(a)
                }
            }
        }
        var zlib: [UInt8] = [0x78, 0x01]
        var offset = 0
        repeat {
            let count = min(65535, raw.count - offset)
            let final: UInt8 = offset + count >= raw.count ? 1 : 0
            zlib.append(final)
            zlib.append(UInt8(count & 0xFF)); zlib.append(UInt8(count >> 8))
            zlib.append(UInt8(~count & 0xFF)); zlib.append(UInt8((~count >> 8) & 0xFF))
            zlib.append(contentsOf: raw[offset..<(offset + count)])
            offset += count
        } while offset < raw.count
        appendBigEndian(&zlib, adler32(raw))

        var png: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
        var header = [UInt8]()
        appendBigEndian(&header, UInt32(width))
        appendBigEndian(&header, UInt32(height))
        header.append(contentsOf: [8, 6, 0, 0, 0])
        chunk(&png, "IHDR", header)
        chunk(&png, "IDAT", zlib)
        chunk(&png, "IEND", [])
        return Data(png)
    }

    private static func chunk(_ png: inout [UInt8], _ type: String, _ data: [UInt8]) {
        appendBigEndian(&png, UInt32(data.count))
        let typed = Array(type.utf8) + data
        png.append(contentsOf: typed)
        appendBigEndian(&png, crc32(typed))
    }

    private static func appendBigEndian(_ bytes: inout [UInt8], _ value: UInt32) {
        bytes.append(UInt8(value >> 24)); bytes.append(UInt8((value >> 16) & 0xFF))
        bytes.append(UInt8((value >> 8) & 0xFF)); bytes.append(UInt8(value & 0xFF))
    }

    private static let crcTable: [UInt32] = (0..<256).map { n in
        var c = UInt32(n)
        for _ in 0..<8 { c = c & 1 != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1 }
        return c
    }

    static func crc32(_ bytes: [UInt8]) -> UInt32 {
        var c: UInt32 = 0xFFFFFFFF
        for b in bytes { c = crcTable[Int((c ^ UInt32(b)) & 0xFF)] ^ (c >> 8) }
        return c ^ 0xFFFFFFFF
    }

    static func adler32(_ bytes: [UInt8]) -> UInt32 {
        var a: UInt32 = 1, b: UInt32 = 0
        for byte in bytes {
            a = (a + UInt32(byte)) % 65521
            b = (b + a) % 65521
        }
        return (b << 16) | a
    }
}
