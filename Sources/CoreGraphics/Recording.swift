import Foundation
import Rasterizer

/// A clip a recording context keeps as a path (device space) rather than as coverage.
public struct CGRecordedClip: Sendable {
    public var path: CGPath
    public var rule: CGPathFillRule
}

/// One drawing operation of a recording context, in device space (y down, the context's pixels).
public enum CGRecordedOperation: @unchecked Sendable {
    /// A filled path, its color straight (not premultiplied) RGBA.
    case fill(CGPath, rule: CGPathFillRule, color: (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat))
    /// A stroked path, with its width and dashes already scaled to device space.
    case stroke(CGPath, width: CGFloat, cap: CGLineCap, join: CGLineJoin, miterLimit: CGFloat, dashes: [CGFloat], phase: CGFloat,
                color: (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat))
    /// Coverage (rasterized text, say) painted in a color.
    case mask(CoverageMask, color: (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat))
    /// An image: `transform` maps its pixel space (y down from the top row, one unit a pixel) to device space.
    case image(CGImage, transform: CGAffineTransform, interpolate: Bool)
    case linearGradient(CGGradient, start: CGPoint, end: CGPoint, options: CGGradientDrawingOptions)
    case radialGradient(CGGradient, startCenter: CGPoint, startRadius: CGFloat, endCenter: CGPoint, endRadius: CGFloat,
                        options: CGGradientDrawingOptions)
}

/// Receives a context's drawing instead of its bitmap (a PDF context): every operation with the state it's
/// drawn in.
public protocol CGContextRecorder: AnyObject {
    func record(_ operation: CGRecordedOperation, alpha: CGFloat, blendMode: CGBlendMode, clips: [CGRecordedClip])
}

extension CGContext {
    /// A context that records its drawing into `recorder` rather than rasterizing it. `size` is the device
    /// space (pixels, y down) the drawing is recorded in; user space starts y-up, as for bitmap contexts.
    public convenience init(recordingTo recorder: any CGContextRecorder, size: CGSize) {
        // A 1×1 bitmap: nothing is rasterized. Coverage masks (text drawn as glyph images) are made at `size`.
        self.init(bitmap: Rasterizer.Bitmap(width: 1, height: 1))
        recordingSize = size
        self.recorder = recorder
        state.ctm = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: size.height)
    }

    /// Starts a new page of a recording context: device space `size`, and a fresh graphics state (user space
    /// y-up, no clip, default colors), as a PDF context's begin-page does.
    public func resetRecording(size: CGSize) {
        recordingSize = size
        stack = []
        currentPath = CGMutablePath()
        state = GState(ctm: CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: size.height))
    }

    /// Whether drawing is recorded (a PDF context), so callers can prefer vector forms (glyph outlines).
    public var isRecording: Bool { recorder != nil }

    func record(_ op: CGRecordedOperation) {
        recorder?.record(op, alpha: state.alpha, blendMode: state.blend, clips: state.recordedClips)
    }

    func recordPaint(fill rule: FillRule?, stroke: Bool) {
        let path = CGPath(elements: currentPath.elements)
        currentPath = CGMutablePath()
        if let rule {
            record(.fill(path, rule: rule == .evenOdd ? .evenOdd : .winding, color: Self.straight(state.fill)))
        }
        if stroke {
            let scale = sqrt(abs(state.ctm.a * state.ctm.d - state.ctm.b * state.ctm.c))
            record(.stroke(path, width: state.lineWidth * scale, cap: state.cap, join: state.join, miterLimit: state.miterLimit,
                           dashes: state.dashes.map { $0 * scale }, phase: state.dashPhase * scale, color: Self.straight(state.stroke)))
        }
    }

    static func straight(_ c: Rasterizer.Color) -> (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat) {
        guard c.a > 0 else { return (0, 0, 0, 0) }
        return (CGFloat(c.r / c.a), CGFloat(c.g / c.a), CGFloat(c.b / c.a), CGFloat(c.a))
    }

    /// The clip's bounds in user space while recording.
    var recordedClipBounds: CGRect {
        var bounds = CGRect(origin: .zero, size: recordingSize)
        for clip in state.recordedClips { bounds = bounds.intersection(clip.path.boundingBox) }
        return bounds.applying(state.ctm.inverted())
    }
}
