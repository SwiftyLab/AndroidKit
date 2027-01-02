// The vector functions of GLKVector2, GLKVector3 and GLKVector4, component by component.

import Foundation

// MARK: GLKVector2

/// A vector from its components.
public func GLKVector2Make(_ x: Float, _ y: Float) -> GLKVector2 { GLKVector2(v: (x, y)) }

/// A vector from the first 2 floats at `values`.
public func GLKVector2MakeWithArray(_ values: UnsafeMutablePointer<Float>!) -> GLKVector2 {
    GLKVector2((0..<2).map { values[$0] })
}

/// Every component negated.
public func GLKVector2Negate(_ vector: GLKVector2) -> GLKVector2 { GLKVector2(vector.array.map { -$0 }) }

/// The vectors combined component by component.
public func GLKVector2Add(_ vectorLeft: GLKVector2, _ vectorRight: GLKVector2) -> GLKVector2 {
    GLKVector2(zip(vectorLeft.array, vectorRight.array).map { $0 + $1 })
}

/// The vectors combined component by component.
public func GLKVector2Subtract(_ vectorLeft: GLKVector2, _ vectorRight: GLKVector2) -> GLKVector2 {
    GLKVector2(zip(vectorLeft.array, vectorRight.array).map { $0 - $1 })
}

/// The vectors combined component by component.
public func GLKVector2Multiply(_ vectorLeft: GLKVector2, _ vectorRight: GLKVector2) -> GLKVector2 {
    GLKVector2(zip(vectorLeft.array, vectorRight.array).map { $0 * $1 })
}

/// The vectors combined component by component.
public func GLKVector2Divide(_ vectorLeft: GLKVector2, _ vectorRight: GLKVector2) -> GLKVector2 {
    GLKVector2(zip(vectorLeft.array, vectorRight.array).map { $0 / $1 })
}

/// Every component combined with `value`.
public func GLKVector2AddScalar(_ vector: GLKVector2, _ value: Float) -> GLKVector2 { GLKVector2(vector.array.map { $0 + value }) }

/// Every component combined with `value`.
public func GLKVector2SubtractScalar(_ vector: GLKVector2, _ value: Float) -> GLKVector2 { GLKVector2(vector.array.map { $0 - value }) }

/// Every component combined with `value`.
public func GLKVector2MultiplyScalar(_ vector: GLKVector2, _ value: Float) -> GLKVector2 { GLKVector2(vector.array.map { $0 * value }) }

/// Every component combined with `value`.
public func GLKVector2DivideScalar(_ vector: GLKVector2, _ value: Float) -> GLKVector2 { GLKVector2(vector.array.map { $0 / value }) }

/// The larger of each pair of components.
public func GLKVector2Maximum(_ vectorLeft: GLKVector2, _ vectorRight: GLKVector2) -> GLKVector2 {
    GLKVector2(zip(vectorLeft.array, vectorRight.array).map { Swift.max($0, $1) })
}

/// The smaller of each pair of components.
public func GLKVector2Minimum(_ vectorLeft: GLKVector2, _ vectorRight: GLKVector2) -> GLKVector2 {
    GLKVector2(zip(vectorLeft.array, vectorRight.array).map { Swift.min($0, $1) })
}

/// Whether the comparison holds for every pair of components.
public func GLKVector2AllEqualToVector2(_ vectorLeft: GLKVector2, _ vectorRight: GLKVector2) -> Bool {
    zip(vectorLeft.array, vectorRight.array).allSatisfy { $0 == $1 }
}

/// Whether the comparison with `value` holds for every component.
public func GLKVector2AllEqualToScalar(_ vector: GLKVector2, _ value: Float) -> Bool {
    vector.array.allSatisfy { $0 == value }
}

/// Whether the comparison holds for every pair of components.
public func GLKVector2AllGreaterThanVector2(_ vectorLeft: GLKVector2, _ vectorRight: GLKVector2) -> Bool {
    zip(vectorLeft.array, vectorRight.array).allSatisfy { $0 > $1 }
}

/// Whether the comparison with `value` holds for every component.
public func GLKVector2AllGreaterThanScalar(_ vector: GLKVector2, _ value: Float) -> Bool {
    vector.array.allSatisfy { $0 > value }
}

/// Whether the comparison holds for every pair of components.
public func GLKVector2AllGreaterThanOrEqualToVector2(_ vectorLeft: GLKVector2, _ vectorRight: GLKVector2) -> Bool {
    zip(vectorLeft.array, vectorRight.array).allSatisfy { $0 >= $1 }
}

/// Whether the comparison with `value` holds for every component.
public func GLKVector2AllGreaterThanOrEqualToScalar(_ vector: GLKVector2, _ value: Float) -> Bool {
    vector.array.allSatisfy { $0 >= value }
}

/// The dot product.
public func GLKVector2DotProduct(_ vectorLeft: GLKVector2, _ vectorRight: GLKVector2) -> Float {
    zip(vectorLeft.array, vectorRight.array).reduce(0) { $0 + $1.0 * $1.1 }
}

/// The vector's length.
public func GLKVector2Length(_ vector: GLKVector2) -> Float { GLKVector2DotProduct(vector, vector).squareRoot() }

/// The vector scaled to length 1.
public func GLKVector2Normalize(_ vector: GLKVector2) -> GLKVector2 {
    GLKVector2MultiplyScalar(vector, 1 / GLKVector2Length(vector))
}

/// The distance between two points.
public func GLKVector2Distance(_ vectorStart: GLKVector2, _ vectorEnd: GLKVector2) -> Float {
    GLKVector2Length(GLKVector2Subtract(vectorEnd, vectorStart))
}

/// The point `t` of the way from `vectorStart` to `vectorEnd`.
public func GLKVector2Lerp(_ vectorStart: GLKVector2, _ vectorEnd: GLKVector2, _ t: Float) -> GLKVector2 {
    GLKVector2(zip(vectorStart.array, vectorEnd.array).map { $0 + ($1 - $0) * t })
}

/// `vectorToProject` projected onto `projectionVector`.
public func GLKVector2Project(_ vectorToProject: GLKVector2, _ projectionVector: GLKVector2) -> GLKVector2 {
    let scale = GLKVector2DotProduct(projectionVector, vectorToProject) / GLKVector2DotProduct(projectionVector, projectionVector)
    return GLKVector2MultiplyScalar(projectionVector, scale)
}

// MARK: GLKVector3

/// A vector from its components.
public func GLKVector3Make(_ x: Float, _ y: Float, _ z: Float) -> GLKVector3 { GLKVector3(v: (x, y, z)) }

/// A vector from the first 3 floats at `values`.
public func GLKVector3MakeWithArray(_ values: UnsafeMutablePointer<Float>!) -> GLKVector3 {
    GLKVector3((0..<3).map { values[$0] })
}

/// Every component negated.
public func GLKVector3Negate(_ vector: GLKVector3) -> GLKVector3 { GLKVector3(vector.array.map { -$0 }) }

/// The vectors combined component by component.
public func GLKVector3Add(_ vectorLeft: GLKVector3, _ vectorRight: GLKVector3) -> GLKVector3 {
    GLKVector3(zip(vectorLeft.array, vectorRight.array).map { $0 + $1 })
}

/// The vectors combined component by component.
public func GLKVector3Subtract(_ vectorLeft: GLKVector3, _ vectorRight: GLKVector3) -> GLKVector3 {
    GLKVector3(zip(vectorLeft.array, vectorRight.array).map { $0 - $1 })
}

/// The vectors combined component by component.
public func GLKVector3Multiply(_ vectorLeft: GLKVector3, _ vectorRight: GLKVector3) -> GLKVector3 {
    GLKVector3(zip(vectorLeft.array, vectorRight.array).map { $0 * $1 })
}

/// The vectors combined component by component.
public func GLKVector3Divide(_ vectorLeft: GLKVector3, _ vectorRight: GLKVector3) -> GLKVector3 {
    GLKVector3(zip(vectorLeft.array, vectorRight.array).map { $0 / $1 })
}

/// Every component combined with `value`.
public func GLKVector3AddScalar(_ vector: GLKVector3, _ value: Float) -> GLKVector3 { GLKVector3(vector.array.map { $0 + value }) }

/// Every component combined with `value`.
public func GLKVector3SubtractScalar(_ vector: GLKVector3, _ value: Float) -> GLKVector3 { GLKVector3(vector.array.map { $0 - value }) }

/// Every component combined with `value`.
public func GLKVector3MultiplyScalar(_ vector: GLKVector3, _ value: Float) -> GLKVector3 { GLKVector3(vector.array.map { $0 * value }) }

/// Every component combined with `value`.
public func GLKVector3DivideScalar(_ vector: GLKVector3, _ value: Float) -> GLKVector3 { GLKVector3(vector.array.map { $0 / value }) }

/// The larger of each pair of components.
public func GLKVector3Maximum(_ vectorLeft: GLKVector3, _ vectorRight: GLKVector3) -> GLKVector3 {
    GLKVector3(zip(vectorLeft.array, vectorRight.array).map { Swift.max($0, $1) })
}

/// The smaller of each pair of components.
public func GLKVector3Minimum(_ vectorLeft: GLKVector3, _ vectorRight: GLKVector3) -> GLKVector3 {
    GLKVector3(zip(vectorLeft.array, vectorRight.array).map { Swift.min($0, $1) })
}

/// Whether the comparison holds for every pair of components.
public func GLKVector3AllEqualToVector3(_ vectorLeft: GLKVector3, _ vectorRight: GLKVector3) -> Bool {
    zip(vectorLeft.array, vectorRight.array).allSatisfy { $0 == $1 }
}

/// Whether the comparison with `value` holds for every component.
public func GLKVector3AllEqualToScalar(_ vector: GLKVector3, _ value: Float) -> Bool {
    vector.array.allSatisfy { $0 == value }
}

/// Whether the comparison holds for every pair of components.
public func GLKVector3AllGreaterThanVector3(_ vectorLeft: GLKVector3, _ vectorRight: GLKVector3) -> Bool {
    zip(vectorLeft.array, vectorRight.array).allSatisfy { $0 > $1 }
}

/// Whether the comparison with `value` holds for every component.
public func GLKVector3AllGreaterThanScalar(_ vector: GLKVector3, _ value: Float) -> Bool {
    vector.array.allSatisfy { $0 > value }
}

/// Whether the comparison holds for every pair of components.
public func GLKVector3AllGreaterThanOrEqualToVector3(_ vectorLeft: GLKVector3, _ vectorRight: GLKVector3) -> Bool {
    zip(vectorLeft.array, vectorRight.array).allSatisfy { $0 >= $1 }
}

/// Whether the comparison with `value` holds for every component.
public func GLKVector3AllGreaterThanOrEqualToScalar(_ vector: GLKVector3, _ value: Float) -> Bool {
    vector.array.allSatisfy { $0 >= value }
}

/// The dot product.
public func GLKVector3DotProduct(_ vectorLeft: GLKVector3, _ vectorRight: GLKVector3) -> Float {
    zip(vectorLeft.array, vectorRight.array).reduce(0) { $0 + $1.0 * $1.1 }
}

/// The vector's length.
public func GLKVector3Length(_ vector: GLKVector3) -> Float { GLKVector3DotProduct(vector, vector).squareRoot() }

/// The vector scaled to length 1.
public func GLKVector3Normalize(_ vector: GLKVector3) -> GLKVector3 {
    GLKVector3MultiplyScalar(vector, 1 / GLKVector3Length(vector))
}

/// The distance between two points.
public func GLKVector3Distance(_ vectorStart: GLKVector3, _ vectorEnd: GLKVector3) -> Float {
    GLKVector3Length(GLKVector3Subtract(vectorEnd, vectorStart))
}

/// The point `t` of the way from `vectorStart` to `vectorEnd`.
public func GLKVector3Lerp(_ vectorStart: GLKVector3, _ vectorEnd: GLKVector3, _ t: Float) -> GLKVector3 {
    GLKVector3(zip(vectorStart.array, vectorEnd.array).map { $0 + ($1 - $0) * t })
}

/// `vectorToProject` projected onto `projectionVector`.
public func GLKVector3Project(_ vectorToProject: GLKVector3, _ projectionVector: GLKVector3) -> GLKVector3 {
    let scale = GLKVector3DotProduct(projectionVector, vectorToProject) / GLKVector3DotProduct(projectionVector, projectionVector)
    return GLKVector3MultiplyScalar(projectionVector, scale)
}

/// The cross product.
public func GLKVector3CrossProduct(_ vectorLeft: GLKVector3, _ vectorRight: GLKVector3) -> GLKVector3 {
    let (a, b) = (vectorLeft.v, vectorRight.v)
    return GLKVector3(v: (a.1 * b.2 - a.2 * b.1, a.2 * b.0 - a.0 * b.2, a.0 * b.1 - a.1 * b.0))
}

// MARK: GLKVector4

/// A vector from its components.
public func GLKVector4Make(_ x: Float, _ y: Float, _ z: Float, _ w: Float) -> GLKVector4 { GLKVector4(v: (x, y, z, w)) }

/// A vector from the first 4 floats at `values`.
public func GLKVector4MakeWithArray(_ values: UnsafeMutablePointer<Float>!) -> GLKVector4 {
    GLKVector4((0..<4).map { values[$0] })
}

/// A vector from `vector` and a `w` component.
public func GLKVector4MakeWithVector3(_ vector: GLKVector3, _ w: Float) -> GLKVector4 {
    GLKVector4(v: (vector.v.0, vector.v.1, vector.v.2, w))
}

/// Every component negated.
public func GLKVector4Negate(_ vector: GLKVector4) -> GLKVector4 { GLKVector4(vector.array.map { -$0 }) }

/// The vectors combined component by component.
public func GLKVector4Add(_ vectorLeft: GLKVector4, _ vectorRight: GLKVector4) -> GLKVector4 {
    GLKVector4(zip(vectorLeft.array, vectorRight.array).map { $0 + $1 })
}

/// The vectors combined component by component.
public func GLKVector4Subtract(_ vectorLeft: GLKVector4, _ vectorRight: GLKVector4) -> GLKVector4 {
    GLKVector4(zip(vectorLeft.array, vectorRight.array).map { $0 - $1 })
}

/// The vectors combined component by component.
public func GLKVector4Multiply(_ vectorLeft: GLKVector4, _ vectorRight: GLKVector4) -> GLKVector4 {
    GLKVector4(zip(vectorLeft.array, vectorRight.array).map { $0 * $1 })
}

/// The vectors combined component by component.
public func GLKVector4Divide(_ vectorLeft: GLKVector4, _ vectorRight: GLKVector4) -> GLKVector4 {
    GLKVector4(zip(vectorLeft.array, vectorRight.array).map { $0 / $1 })
}

/// Every component combined with `value`.
public func GLKVector4AddScalar(_ vector: GLKVector4, _ value: Float) -> GLKVector4 { GLKVector4(vector.array.map { $0 + value }) }

/// Every component combined with `value`.
public func GLKVector4SubtractScalar(_ vector: GLKVector4, _ value: Float) -> GLKVector4 { GLKVector4(vector.array.map { $0 - value }) }

/// Every component combined with `value`.
public func GLKVector4MultiplyScalar(_ vector: GLKVector4, _ value: Float) -> GLKVector4 { GLKVector4(vector.array.map { $0 * value }) }

/// Every component combined with `value`.
public func GLKVector4DivideScalar(_ vector: GLKVector4, _ value: Float) -> GLKVector4 { GLKVector4(vector.array.map { $0 / value }) }

/// The larger of each pair of components.
public func GLKVector4Maximum(_ vectorLeft: GLKVector4, _ vectorRight: GLKVector4) -> GLKVector4 {
    GLKVector4(zip(vectorLeft.array, vectorRight.array).map { Swift.max($0, $1) })
}

/// The smaller of each pair of components.
public func GLKVector4Minimum(_ vectorLeft: GLKVector4, _ vectorRight: GLKVector4) -> GLKVector4 {
    GLKVector4(zip(vectorLeft.array, vectorRight.array).map { Swift.min($0, $1) })
}

/// Whether the comparison holds for every pair of components.
public func GLKVector4AllEqualToVector4(_ vectorLeft: GLKVector4, _ vectorRight: GLKVector4) -> Bool {
    zip(vectorLeft.array, vectorRight.array).allSatisfy { $0 == $1 }
}

/// Whether the comparison with `value` holds for every component.
public func GLKVector4AllEqualToScalar(_ vector: GLKVector4, _ value: Float) -> Bool {
    vector.array.allSatisfy { $0 == value }
}

/// Whether the comparison holds for every pair of components.
public func GLKVector4AllGreaterThanVector4(_ vectorLeft: GLKVector4, _ vectorRight: GLKVector4) -> Bool {
    zip(vectorLeft.array, vectorRight.array).allSatisfy { $0 > $1 }
}

/// Whether the comparison with `value` holds for every component.
public func GLKVector4AllGreaterThanScalar(_ vector: GLKVector4, _ value: Float) -> Bool {
    vector.array.allSatisfy { $0 > value }
}

/// Whether the comparison holds for every pair of components.
public func GLKVector4AllGreaterThanOrEqualToVector4(_ vectorLeft: GLKVector4, _ vectorRight: GLKVector4) -> Bool {
    zip(vectorLeft.array, vectorRight.array).allSatisfy { $0 >= $1 }
}

/// Whether the comparison with `value` holds for every component.
public func GLKVector4AllGreaterThanOrEqualToScalar(_ vector: GLKVector4, _ value: Float) -> Bool {
    vector.array.allSatisfy { $0 >= value }
}

/// The dot product.
public func GLKVector4DotProduct(_ vectorLeft: GLKVector4, _ vectorRight: GLKVector4) -> Float {
    zip(vectorLeft.array, vectorRight.array).reduce(0) { $0 + $1.0 * $1.1 }
}

/// The vector's length.
public func GLKVector4Length(_ vector: GLKVector4) -> Float { GLKVector4DotProduct(vector, vector).squareRoot() }

/// The vector scaled to length 1.
public func GLKVector4Normalize(_ vector: GLKVector4) -> GLKVector4 {
    GLKVector4MultiplyScalar(vector, 1 / GLKVector4Length(vector))
}

/// The distance between two points.
public func GLKVector4Distance(_ vectorStart: GLKVector4, _ vectorEnd: GLKVector4) -> Float {
    GLKVector4Length(GLKVector4Subtract(vectorEnd, vectorStart))
}

/// The point `t` of the way from `vectorStart` to `vectorEnd`.
public func GLKVector4Lerp(_ vectorStart: GLKVector4, _ vectorEnd: GLKVector4, _ t: Float) -> GLKVector4 {
    GLKVector4(zip(vectorStart.array, vectorEnd.array).map { $0 + ($1 - $0) * t })
}

/// `vectorToProject` projected onto `projectionVector`.
public func GLKVector4Project(_ vectorToProject: GLKVector4, _ projectionVector: GLKVector4) -> GLKVector4 {
    let scale = GLKVector4DotProduct(projectionVector, vectorToProject) / GLKVector4DotProduct(projectionVector, projectionVector)
    return GLKVector4MultiplyScalar(projectionVector, scale)
}

/// The cross product of the `x`, `y` and `z` components, with `w` 0.
public func GLKVector4CrossProduct(_ vectorLeft: GLKVector4, _ vectorRight: GLKVector4) -> GLKVector4 {
    let (a, b) = (vectorLeft.v, vectorRight.v)
    return GLKVector4(v: (a.1 * b.2 - a.2 * b.1, a.2 * b.0 - a.0 * b.2, a.0 * b.1 - a.1 * b.0, 0))
}
