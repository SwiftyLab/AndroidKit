import Foundation
import CoreGraphics
import UIKitFoundationShims

/// The glyphs bars draw where iOS uses SF Symbols, which Android doesn't have: system bar button items, the
/// back chevron and the search field's magnifying glass. Each is a simple vector path drawn into a template
/// image (so it takes the button's tint), cached per screen scale.
@MainActor enum _BarGlyphs {
    private static var cache: [String: UIImage] = [:]

    /// The template image for a system item that iOS shows as a symbol, or nil for the ones it shows as text.
    static func image(for item: UIBarButtonItem.SystemItem) -> UIImage? {
        switch item {
        case .add, .compose, .reply, .action, .organize, .bookmarks, .search, .refresh, .stop, .camera, .trash,
             .play, .pause, .rewind, .fastForward, .undo, .redo, .pageCurl, .writingTools:
            return cached("item\(item.rawValue)", size: CGSize(width: 24, height: 24)) { ctx in draw(item, in: ctx) }
        default:
            return nil
        }
    }

    /// The close item: a gray circle with an x, which iOS doesn't tint. Drawn for the current appearance.
    static func closeImage(dark: Bool) -> UIImage {
        cached("close\(dark)", size: CGSize(width: 30, height: 30), template: false) { ctx in
            ctx.setFillColor(dark ? CGColor(red: 118 / 255, green: 118 / 255, blue: 128 / 255, alpha: 0.24)
                                  : CGColor(red: 118 / 255, green: 118 / 255, blue: 128 / 255, alpha: 0.12))
            ctx.fillEllipse(in: CGRect(x: 0, y: 0, width: 30, height: 30))
            ctx.setStrokeColor(dark ? CGColor(red: 235 / 255, green: 235 / 255, blue: 245 / 255, alpha: 0.6)
                                    : CGColor(red: 60 / 255, green: 60 / 255, blue: 67 / 255, alpha: 0.6))
            stroke(ctx, width: 2.4) { p in
                p.move(to: CGPoint(x: 10.5, y: 10.5)); p.addLine(to: CGPoint(x: 19.5, y: 19.5))
                p.move(to: CGPoint(x: 19.5, y: 10.5)); p.addLine(to: CGPoint(x: 10.5, y: 19.5))
            }
        }
    }

    /// iOS's back chevron (`chevron.backward`), 13 by 21 points.
    static var backChevron: UIImage {
        cached("chevron", size: CGSize(width: 13, height: 21)) { ctx in
            stroke(ctx, width: 3) { p in
                p.move(to: CGPoint(x: 10.5, y: 2)); p.addLine(to: CGPoint(x: 2.5, y: 10.5)); p.addLine(to: CGPoint(x: 10.5, y: 19))
            }
        }
    }

    /// Material's back arrow (its `arrow_back` icon), 24 by 24 points.
    static var backArrow: UIImage {
        cached("arrow", size: CGSize(width: 24, height: 24)) { ctx in
            fill(ctx) { p in
                p.move(to: pt(20, 11))
                for point in [pt(7.83, 11), pt(13.42, 5.41), pt(12, 4), pt(4, 12), pt(12, 20), pt(13.41, 18.59), pt(7.83, 13), pt(20, 13)] {
                    p.addLine(to: point)
                }
                p.closeSubpath()
            }
        }
    }

    static func backIndicator(_ style: UITheme.Controls.NavigationBar.BackIndicator) -> UIImage { style == .arrow ? backArrow : backChevron }

    /// The search field's magnifying glass, 16 by 16 points.
    static var magnifier: UIImage {
        cached("magnifier", size: CGSize(width: 16, height: 16)) { ctx in
            stroke(ctx, width: 1.8) { p in
                ellipse(p, CGRect(x: 1.5, y: 1.5, width: 10, height: 10))
                p.move(to: CGPoint(x: 10.2, y: 10.2)); p.addLine(to: CGPoint(x: 14.5, y: 14.5))
            }
        }
    }

    // MARK: Drawing

    private static func cached(_ key: String, size: CGSize, template: Bool = true, draw: (CGContext) -> Void) -> UIImage {
        let scale = UIScreen._mainScale
        let full = "\(key)@\(scale)"
        if let image = cache[full] { return image }
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        let image = UIGraphicsImageRenderer(size: size, format: format).image { rc in
            let ctx = rc.cgContext
            ctx.setFillColor(CGColor(gray: 0, alpha: 1))
            ctx.setStrokeColor(CGColor(gray: 0, alpha: 1))
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            draw(ctx)
        }
        let result = template ? image.withRenderingMode(.alwaysTemplate) : image.withRenderingMode(.alwaysOriginal)
        cache[full] = result
        return result
    }

    private static func stroke(_ ctx: CGContext, width: CGFloat, _ build: (CGMutablePath) -> Void) {
        let p = CGMutablePath()
        build(p)
        ctx.setLineWidth(width)
        ctx.beginPath()
        ctx.addPath(p)
        ctx.strokePath()
    }

    private static func fill(_ ctx: CGContext, _ build: (CGMutablePath) -> Void) {
        let p = CGMutablePath()
        build(p)
        ctx.beginPath()
        ctx.addPath(p)
        ctx.fillPath()
    }

    /// An arc as a polyline, with angles in degrees in UIKit's y-down space (increasing is clockwise on
    /// screen), so the direction doesn't depend on how a context flips its arcs.
    private static func arc(_ p: CGMutablePath, center c: CGPoint, radius r: CGFloat, from a0: CGFloat, to a1: CGFloat, move: Bool) {
        let steps = max(8, Int(abs(a1 - a0) / 6))
        for i in 0...steps {
            let a = (a0 + (a1 - a0) * CGFloat(i) / CGFloat(steps)) * .pi / 180
            let pt = CGPoint(x: c.x + r * cos(a), y: c.y + r * sin(a))
            if i == 0 && move { p.move(to: pt) } else { p.addLine(to: pt) }
        }
    }

    private static func ellipse(_ p: CGMutablePath, _ rect: CGRect) {
        arc(p, center: CGPoint(x: rect.midX, y: rect.midY), radius: rect.width / 2, from: 0, to: 360, move: true)
        p.closeSubpath()
    }

    private static func roundedRect(_ p: CGMutablePath, _ r: CGRect, radius: CGFloat) {
        p.move(to: CGPoint(x: r.minX + radius, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - radius, y: r.minY))
        arc(p, center: CGPoint(x: r.maxX - radius, y: r.minY + radius), radius: radius, from: -90, to: 0, move: false)
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - radius))
        arc(p, center: CGPoint(x: r.maxX - radius, y: r.maxY - radius), radius: radius, from: 0, to: 90, move: false)
        p.addLine(to: CGPoint(x: r.minX + radius, y: r.maxY))
        arc(p, center: CGPoint(x: r.minX + radius, y: r.maxY - radius), radius: radius, from: 90, to: 180, move: false)
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + radius))
        arc(p, center: CGPoint(x: r.minX + radius, y: r.minY + radius), radius: radius, from: 180, to: 270, move: false)
        p.closeSubpath()
    }

    private static func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    // Original paths on a 24-point canvas: a generic icon for each item's meaning, not copies of SF Symbols.
    private static func draw(_ item: UIBarButtonItem.SystemItem, in ctx: CGContext) {
        switch item {
        case .add:
            stroke(ctx, width: 2.2) { p in
                p.move(to: pt(12, 4)); p.addLine(to: pt(12, 20))
                p.move(to: pt(4, 12)); p.addLine(to: pt(20, 12))
            }
        case .stop:
            stroke(ctx, width: 2.2) { p in
                p.move(to: pt(6, 6)); p.addLine(to: pt(18, 18))
                p.move(to: pt(18, 6)); p.addLine(to: pt(6, 18))
            }
        case .refresh:
            stroke(ctx, width: 2) { p in arc(p, center: pt(12, 13), radius: 8, from: -55, to: 265, move: true) }
            fill(ctx) { p in
                p.move(to: pt(15.5, 5)); p.addLine(to: pt(10.5, 1.2)); p.addLine(to: pt(10.5, 8.8)); p.closeSubpath()
            }
        case .action:
            stroke(ctx, width: 1.8) { p in
                p.move(to: pt(8.5, 9.5)); p.addLine(to: pt(5.5, 9.5)); p.addLine(to: pt(5.5, 21.5))
                p.addLine(to: pt(18.5, 21.5)); p.addLine(to: pt(18.5, 9.5)); p.addLine(to: pt(15.5, 9.5))
                p.move(to: pt(12, 2.5)); p.addLine(to: pt(12, 14.5))
                p.move(to: pt(8.5, 6)); p.addLine(to: pt(12, 2.5)); p.addLine(to: pt(15.5, 6))
            }
        case .compose:
            stroke(ctx, width: 1.8) { p in
                p.move(to: pt(13, 4.5)); p.addLine(to: pt(6.5, 4.5))
                arc(p, center: pt(6.5, 6.5), radius: 2, from: 270, to: 180, move: false)
                p.addLine(to: pt(4.5, 18.5))
                arc(p, center: pt(6.5, 18.5), radius: 2, from: 180, to: 90, move: false)
                p.addLine(to: pt(17.5, 20.5))
                arc(p, center: pt(17.5, 18.5), radius: 2, from: 90, to: 0, move: false)
                p.addLine(to: pt(19.5, 11.5))
            }
            stroke(ctx, width: 2.2) { p in p.move(to: pt(10, 14)); p.addLine(to: pt(20.5, 3.5)) }
        case .reply:
            stroke(ctx, width: 2) { p in
                p.move(to: pt(9, 5)); p.addLine(to: pt(3, 11)); p.addLine(to: pt(9, 17))
                p.move(to: pt(3.5, 11)); p.addLine(to: pt(13, 11))
                p.addCurve(to: pt(21, 19.5), control1: pt(18.5, 11), control2: pt(21, 14.5))
            }
        case .organize:
            stroke(ctx, width: 1.8) { p in
                p.move(to: pt(3, 7)); p.addLine(to: pt(9, 7)); p.addLine(to: pt(11, 9)); p.addLine(to: pt(21, 9))
                p.addLine(to: pt(21, 19.5)); p.addLine(to: pt(3, 19.5)); p.closeSubpath()
            }
        case .bookmarks:
            stroke(ctx, width: 1.7) { p in
                p.move(to: pt(12, 7)); p.addLine(to: pt(3, 5)); p.addLine(to: pt(3, 18)); p.addLine(to: pt(12, 20))
                p.addLine(to: pt(21, 18)); p.addLine(to: pt(21, 5)); p.addLine(to: pt(12, 7)); p.addLine(to: pt(12, 20))
            }
        case .search:
            stroke(ctx, width: 2) { p in ellipse(p, CGRect(x: 3.5, y: 3.5, width: 13, height: 13)) }
            stroke(ctx, width: 2.6) { p in p.move(to: pt(15, 15)); p.addLine(to: pt(20.5, 20.5)) }
        case .camera:
            stroke(ctx, width: 1.8) { p in
                p.move(to: pt(8, 7)); p.addLine(to: pt(9.5, 4.5)); p.addLine(to: pt(14.5, 4.5)); p.addLine(to: pt(16, 7))
                roundedRect(p, CGRect(x: 2.5, y: 7, width: 19, height: 13), radius: 3)
                ellipse(p, CGRect(x: 8.2, y: 9.7, width: 7.6, height: 7.6))
            }
        case .trash:
            stroke(ctx, width: 1.8) { p in
                p.move(to: pt(3.5, 6)); p.addLine(to: pt(20.5, 6))
                p.move(to: pt(9, 6)); p.addLine(to: pt(9.5, 3.2)); p.addLine(to: pt(14.5, 3.2)); p.addLine(to: pt(15, 6))
                p.move(to: pt(6, 6)); p.addLine(to: pt(7, 21)); p.addLine(to: pt(17, 21)); p.addLine(to: pt(18, 6))
                p.move(to: pt(10, 10)); p.addLine(to: pt(10.3, 17))
                p.move(to: pt(14, 10)); p.addLine(to: pt(13.7, 17))
            }
        case .play:
            fill(ctx) { p in p.move(to: pt(6.5, 3.5)); p.addLine(to: pt(20, 12)); p.addLine(to: pt(6.5, 20.5)); p.closeSubpath() }
        case .pause:
            fill(ctx) { p in
                roundedRect(p, CGRect(x: 5.5, y: 4, width: 4.5, height: 16), radius: 1)
                roundedRect(p, CGRect(x: 14, y: 4, width: 4.5, height: 16), radius: 1)
            }
        case .rewind:
            fill(ctx) { p in
                p.move(to: pt(11.5, 6)); p.addLine(to: pt(2.5, 12)); p.addLine(to: pt(11.5, 18)); p.closeSubpath()
                p.move(to: pt(21.5, 6)); p.addLine(to: pt(12.5, 12)); p.addLine(to: pt(21.5, 18)); p.closeSubpath()
            }
        case .fastForward:
            fill(ctx) { p in
                p.move(to: pt(2.5, 6)); p.addLine(to: pt(11.5, 12)); p.addLine(to: pt(2.5, 18)); p.closeSubpath()
                p.move(to: pt(12.5, 6)); p.addLine(to: pt(21.5, 12)); p.addLine(to: pt(12.5, 18)); p.closeSubpath()
            }
        case .undo, .redo:
            let flip = item == .redo
            func f(_ x: CGFloat, _ y: CGFloat) -> CGPoint { pt(flip ? 24 - x : x, y) }
            stroke(ctx, width: 2) { p in
                p.move(to: f(8, 3.5)); p.addLine(to: f(3.5, 8)); p.addLine(to: f(8, 12.5))
                p.move(to: f(4, 8)); p.addLine(to: f(14, 8))
                p.addCurve(to: f(14, 20), control1: f(21.5, 8), control2: f(21.5, 20))
                p.addLine(to: f(8, 20))
            }
        case .pageCurl:
            stroke(ctx, width: 1.7) { p in
                p.move(to: pt(5, 3)); p.addLine(to: pt(19, 3)); p.addLine(to: pt(19, 14)); p.addLine(to: pt(12.5, 21))
                p.addLine(to: pt(5, 21)); p.closeSubpath()
                p.move(to: pt(19, 14)); p.addLine(to: pt(12.5, 14)); p.addLine(to: pt(12.5, 21))
            }
        case .writingTools:
            stroke(ctx, width: 2.2) { p in p.move(to: pt(4, 20)); p.addLine(to: pt(14.5, 9.5)) }
            fill(ctx) { p in
                // A four-pointed sparkle.
                let c = pt(18, 6)
                p.move(to: pt(c.x, c.y - 4.5))
                p.addQuadCurve(to: pt(c.x + 4.5, c.y), control: pt(c.x + 0.8, c.y - 0.8))
                p.addQuadCurve(to: pt(c.x, c.y + 4.5), control: pt(c.x + 0.8, c.y + 0.8))
                p.addQuadCurve(to: pt(c.x - 4.5, c.y), control: pt(c.x - 0.8, c.y + 0.8))
                p.addQuadCurve(to: pt(c.x, c.y - 4.5), control: pt(c.x - 0.8, c.y - 0.8))
                p.closeSubpath()
            }
        default:
            break
        }
    }
}
