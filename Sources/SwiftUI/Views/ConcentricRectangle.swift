// ConcentricRectangle: a rectangle whose corners follow its container's. AndroidKit's containers have square
// corners, so a concentric corner takes its minimum radius (0 without one) and a fixed corner its radius.
import UIKit

/// A rectangle with corners concentric with its container's, or of fixed radii.
public struct ConcentricRectangle: Shape, Sendable {
    var topLeading: Edge.Corner.Style
    var topTrailing: Edge.Corner.Style
    var bottomLeading: Edge.Corner.Style
    var bottomTrailing: Edge.Corner.Style

    /// Concentric corners all round.
    public init() {
        self.init(topLeadingCorner: .concentric, topTrailingCorner: .concentric, bottomLeadingCorner: .concentric, bottomTrailingCorner: .concentric)
    }

    /// Every corner in `corners`' style. `isUniform` makes them all the same, which they are on Android anyway.
    public init(corners: Edge.Corner.Style, isUniform: Bool = false) {
        self.init(topLeadingCorner: corners, topTrailingCorner: corners, bottomLeadingCorner: corners, bottomTrailingCorner: corners)
    }

    public init(topLeadingCorner: Edge.Corner.Style = .concentric, topTrailingCorner: Edge.Corner.Style = .concentric,
                bottomLeadingCorner: Edge.Corner.Style = .concentric, bottomTrailingCorner: Edge.Corner.Style = .concentric) {
        topLeading = topLeadingCorner
        topTrailing = topTrailingCorner
        bottomLeading = bottomLeadingCorner
        bottomTrailing = bottomTrailingCorner
    }

    public init(uniformTopCorners: Edge.Corner.Style = .concentric, uniformBottomCorners: Edge.Corner.Style = .concentric) {
        self.init(topLeadingCorner: uniformTopCorners, topTrailingCorner: uniformTopCorners, bottomLeadingCorner: uniformBottomCorners,
                  bottomTrailingCorner: uniformBottomCorners)
    }

    public init(uniformTopCorners: Edge.Corner.Style = .concentric, bottomLeadingCorner: Edge.Corner.Style = .concentric,
                bottomTrailingCorner: Edge.Corner.Style = .concentric) {
        self.init(topLeadingCorner: uniformTopCorners, topTrailingCorner: uniformTopCorners, bottomLeadingCorner: bottomLeadingCorner,
                  bottomTrailingCorner: bottomTrailingCorner)
    }

    public init(uniformBottomCorners: Edge.Corner.Style = .concentric, topLeadingCorner: Edge.Corner.Style = .concentric,
                topTrailingCorner: Edge.Corner.Style = .concentric) {
        self.init(topLeadingCorner: topLeadingCorner, topTrailingCorner: topTrailingCorner, bottomLeadingCorner: uniformBottomCorners,
                  bottomTrailingCorner: uniformBottomCorners)
    }

    public init(uniformLeadingCorners: Edge.Corner.Style = .concentric, uniformTrailingCorners: Edge.Corner.Style = .concentric) {
        self.init(topLeadingCorner: uniformLeadingCorners, topTrailingCorner: uniformTrailingCorners, bottomLeadingCorner: uniformLeadingCorners,
                  bottomTrailingCorner: uniformTrailingCorners)
    }

    public init(uniformLeadingCorners: Edge.Corner.Style = .concentric, topTrailingCorner: Edge.Corner.Style = .concentric,
                bottomTrailingCorner: Edge.Corner.Style = .concentric) {
        self.init(topLeadingCorner: uniformLeadingCorners, topTrailingCorner: topTrailingCorner, bottomLeadingCorner: uniformLeadingCorners,
                  bottomTrailingCorner: bottomTrailingCorner)
    }

    public init(uniformTrailingCorners: Edge.Corner.Style = .concentric, topLeadingCorner: Edge.Corner.Style = .concentric,
                bottomLeadingCorner: Edge.Corner.Style = .concentric) {
        self.init(topLeadingCorner: topLeadingCorner, topTrailingCorner: uniformTrailingCorners, bottomLeadingCorner: bottomLeadingCorner,
                  bottomTrailingCorner: uniformTrailingCorners)
    }

    nonisolated public func path(in rect: CGRect) -> Path {
        UnevenRoundedRectangle(topLeadingRadius: topLeading.radius(container: nil, inset: 0),
                               bottomLeadingRadius: bottomLeading.radius(container: nil, inset: 0),
                               bottomTrailingRadius: bottomTrailing.radius(container: nil, inset: 0),
                               topTrailingRadius: topTrailing.radius(container: nil, inset: 0)).path(in: rect)
    }

    /// The corners' radii, which animate.
    public var animatableData: AnimatableData {
        get {
            AnimatableData(radii: [topLeading, topTrailing, bottomLeading, bottomTrailing].map { Double($0.radius(container: nil, inset: 0)) })
        }
        set {
            func style(_ index: Int) -> Edge.Corner.Style { .fixed(CGFloat(newValue.radii.indices.contains(index) ? newValue.radii[index] : 0)) }
            topLeading = style(0)
            topTrailing = style(1)
            bottomLeading = style(2)
            bottomTrailing = style(3)
        }
    }

    /// The four corners' radii: top leading, top trailing, bottom leading, bottom trailing.
    public struct AnimatableData: VectorArithmetic, Equatable, Sendable {
        var radii: [Double]

        public static var zero: AnimatableData { AnimatableData(radii: [0, 0, 0, 0]) }

        public static func + (lhs: AnimatableData, rhs: AnimatableData) -> AnimatableData {
            AnimatableData(radii: zip(lhs.padded, rhs.padded).map { $0 + $1 })
        }

        public static func - (lhs: AnimatableData, rhs: AnimatableData) -> AnimatableData {
            AnimatableData(radii: zip(lhs.padded, rhs.padded).map { $0 - $1 })
        }

        public mutating func scale(by rhs: Double) { radii = padded.map { $0 * rhs } }

        public var magnitudeSquared: Double { radii.reduce(0) { $0 + $1 * $1 } }

        private var padded: [Double] { radii + Array(repeating: 0, count: max(0, 4 - radii.count)) }
    }
}

extension Shape where Self == ConcentricRectangle {
    public static func rect(corners: Edge.Corner.Style, isUniform: Bool = false) -> Self { ConcentricRectangle(corners: corners, isUniform: isUniform) }

    public static func rect(topLeadingCorner: Edge.Corner.Style, topTrailingCorner: Edge.Corner.Style, bottomLeadingCorner: Edge.Corner.Style,
                            bottomTrailingCorner: Edge.Corner.Style) -> Self {
        ConcentricRectangle(topLeadingCorner: topLeadingCorner, topTrailingCorner: topTrailingCorner, bottomLeadingCorner: bottomLeadingCorner,
                            bottomTrailingCorner: bottomTrailingCorner)
    }

    public static func rect(uniformTopCorners: Edge.Corner.Style, uniformBottomCorners: Edge.Corner.Style) -> Self {
        ConcentricRectangle(uniformTopCorners: uniformTopCorners, uniformBottomCorners: uniformBottomCorners)
    }

    public static func rect(uniformTopCorners: Edge.Corner.Style, bottomLeadingCorner: Edge.Corner.Style, bottomTrailingCorner: Edge.Corner.Style) -> Self {
        ConcentricRectangle(uniformTopCorners: uniformTopCorners, bottomLeadingCorner: bottomLeadingCorner, bottomTrailingCorner: bottomTrailingCorner)
    }

    public static func rect(uniformBottomCorners: Edge.Corner.Style, topLeadingCorner: Edge.Corner.Style, topTrailingCorner: Edge.Corner.Style) -> Self {
        ConcentricRectangle(uniformBottomCorners: uniformBottomCorners, topLeadingCorner: topLeadingCorner, topTrailingCorner: topTrailingCorner)
    }

    public static func rect(uniformLeadingCorners: Edge.Corner.Style, uniformTrailingCorners: Edge.Corner.Style) -> Self {
        ConcentricRectangle(uniformLeadingCorners: uniformLeadingCorners, uniformTrailingCorners: uniformTrailingCorners)
    }

    public static func rect(uniformLeadingCorners: Edge.Corner.Style, topTrailingCorner: Edge.Corner.Style, bottomTrailingCorner: Edge.Corner.Style) -> Self {
        ConcentricRectangle(uniformLeadingCorners: uniformLeadingCorners, topTrailingCorner: topTrailingCorner, bottomTrailingCorner: bottomTrailingCorner)
    }

    public static func rect(uniformTrailingCorners: Edge.Corner.Style, topLeadingCorner: Edge.Corner.Style, bottomLeadingCorner: Edge.Corner.Style) -> Self {
        ConcentricRectangle(uniformTrailingCorners: uniformTrailingCorners, topLeadingCorner: topLeadingCorner, bottomLeadingCorner: bottomLeadingCorner)
    }
}
