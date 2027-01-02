// Visual effects that transform the view by a matrix: transformEffect, rotation3DEffect, and blendMode.
import UIKit

extension VisualEffect {
    /// The steps that draw the view transformed by `transform` about `anchor`: a rotation, a scale and another
    /// rotation (the matrix's singular value decomposition), all about `anchor`.
    private func adding(_ transform: CGAffineTransform, about anchor: UnitPoint) -> _VisualEffectChain {
        // As a column-vector matrix [[m00, m01], [m10, m11]].
        let m00 = transform.a, m01 = transform.c, m10 = transform.b, m11 = transform.d
        let e = (m00 + m11) / 2, f = (m00 - m11) / 2, g = (m10 + m01) / 2, h = (m10 - m01) / 2
        let q = (e * e + h * h).squareRoot(), r = (f * f + g * g).squareRoot()
        let a1 = atan2(g, f), a2 = atan2(h, e)
        let first = (a2 - a1) / 2, second = (a2 + a1) / 2
        return _VisualEffectChain(steps: _steps + [
            .rotation(Angle(radians: Double(first)), anchor),
            .scale(CGSize(width: q + r, height: q - r), anchor),
            .rotation(Angle(radians: Double(second)), anchor),
        ])
    }

    /// Transforms the view's drawing, in its own coordinates (from its top-leading corner).
    public func transformEffect(_ transform: CGAffineTransform) -> some VisualEffect {
        adding(CGAffineTransform(a: transform.a, b: transform.b, c: transform.c, d: transform.d, tx: 0, ty: 0), about: .topLeading)
            .offset(x: transform.tx, y: transform.ty)
    }

    /// Transforms the view's drawing by a projection. Android draws its affine part: perspective is dropped.
    public func transformEffect(_ transform: ProjectionTransform) -> some VisualEffect {
        transformEffect(CGAffineTransform(a: transform.m11, b: transform.m12, c: transform.m21, d: transform.m22, tx: transform.m31, ty: transform.m32))
    }

    /// Rotates the view's drawing about an axis in 3D. As `View.rotation3DEffect`, Android draws it flattened onto
    /// the screen, without perspective.
    public func rotation3DEffect(_ angle: Angle, axis: (x: CGFloat, y: CGFloat, z: CGFloat), anchor: UnitPoint = .center,
                                 anchorZ: CGFloat = 0, perspective: CGFloat = 1) -> some VisualEffect {
        adding(_flattenedRotation(angle, axis: axis), about: anchor)
    }

    /// Blends the view with what's behind it. As `View.blendMode(_:)` here, the view is drawn normally.
    public func blendMode(_ blendMode: BlendMode) -> some VisualEffect { self }
}

extension UIViewRepresentable {
    /// A representable has no body: SwiftUI shows its UIKit view.
    public var body: Never { fatalError("\(Self.self) is a UIViewRepresentable, which has no body") }
}

extension UIViewControllerRepresentable {
    /// A representable has no body: SwiftUI shows its view controller's view.
    public var body: Never { fatalError("\(Self.self) is a UIViewControllerRepresentable, which has no body") }
}
