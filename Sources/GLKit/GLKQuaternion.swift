// GLKQuaternion: rotations as unit quaternions, `x`, `y`, `z` the vector part and `w` the scalar.

#if canImport(Glibc)
import Glibc
#elseif canImport(Android)
import Android
#endif
import Foundation

/// The quaternion of no rotation.
public let GLKQuaternionIdentity: GLKQuaternion = GLKQuaternion(q: (0, 0, 0, 1))

public func GLKQuaternionMake(_ x: Float, _ y: Float, _ z: Float, _ w: Float) -> GLKQuaternion {
    GLKQuaternion(q: (x, y, z, w))
}

/// A quaternion from a vector part and a scalar part.
public func GLKQuaternionMakeWithVector3(_ vector: GLKVector3, _ scalar: Float) -> GLKQuaternion {
    GLKQuaternion(q: (vector.x, vector.y, vector.z, scalar))
}

/// A quaternion from 4 floats at `values`: `x`, `y`, `z`, `w`.
public func GLKQuaternionMakeWithArray(_ values: UnsafeMutablePointer<Float>!) -> GLKQuaternion {
    GLKQuaternion(q: (values[0], values[1], values[2], values[3]))
}

/// The rotation by `radians` about the axis (`x`, `y`, `z`). Pass a unit axis for a unit quaternion.
public func GLKQuaternionMakeWithAngleAndAxis(_ radians: Float, _ x: Float, _ y: Float, _ z: Float) -> GLKQuaternion {
    let half = radians / 2, scale = sin(half)
    return GLKQuaternion(q: (x * scale, y * scale, z * scale, cos(half)))
}

public func GLKQuaternionMakeWithAngleAndVector3Axis(_ radians: Float, _ axisVector: GLKVector3) -> GLKQuaternion {
    GLKQuaternionMakeWithAngleAndAxis(radians, axisVector.x, axisVector.y, axisVector.z)
}

/// The rotation of a rotation matrix's upper-left 3x3.
public func GLKQuaternionMakeWithMatrix4(_ matrix: GLKMatrix4) -> GLKQuaternion {
    GLKQuaternionMakeWithMatrix3(GLKMatrix4GetMatrix3(matrix))
}

/// The rotation of a rotation matrix.
public func GLKQuaternionMakeWithMatrix3(_ matrix: GLKMatrix3) -> GLKQuaternion {
    // Row r, column c is m[c * 3 + r]; the largest of the diagonal terms picks the stable formula.
    let a = matrix.array
    func e(_ r: Int, _ c: Int) -> Float { a[c * 3 + r] }
    let trace = e(0, 0) + e(1, 1) + e(2, 2)
    if trace > 0 {
        let s = (trace + 1).squareRoot() * 2
        return GLKQuaternionMake((e(2, 1) - e(1, 2)) / s, (e(0, 2) - e(2, 0)) / s, (e(1, 0) - e(0, 1)) / s, s / 4)
    } else if e(0, 0) > e(1, 1), e(0, 0) > e(2, 2) {
        let s = (1 + e(0, 0) - e(1, 1) - e(2, 2)).squareRoot() * 2
        return GLKQuaternionMake(s / 4, (e(0, 1) + e(1, 0)) / s, (e(0, 2) + e(2, 0)) / s, (e(2, 1) - e(1, 2)) / s)
    } else if e(1, 1) > e(2, 2) {
        let s = (1 + e(1, 1) - e(0, 0) - e(2, 2)).squareRoot() * 2
        return GLKQuaternionMake((e(0, 1) + e(1, 0)) / s, s / 4, (e(1, 2) + e(2, 1)) / s, (e(0, 2) - e(2, 0)) / s)
    } else {
        let s = (1 + e(2, 2) - e(0, 0) - e(1, 1)).squareRoot() * 2
        return GLKQuaternionMake((e(0, 2) + e(2, 0)) / s, (e(1, 2) + e(2, 1)) / s, s / 4, (e(1, 0) - e(0, 1)) / s)
    }
}

/// The rotation angle in radians.
public func GLKQuaternionAngle(_ quaternion: GLKQuaternion) -> Float {
    2 * acos(Swift.max(-1, Swift.min(1, quaternion.w)))
}

/// The rotation axis, of unit length.
public func GLKQuaternionAxis(_ quaternion: GLKQuaternion) -> GLKVector3 {
    let scale = 1 / sin(GLKQuaternionAngle(quaternion) / 2)
    return GLKVector3MultiplyScalar(quaternion.v, scale)
}

public func GLKQuaternionAdd(_ quaternionLeft: GLKQuaternion, _ quaternionRight: GLKQuaternion) -> GLKQuaternion {
    GLKQuaternion(zip(quaternionLeft.array, quaternionRight.array).map { $0 + $1 })
}

public func GLKQuaternionSubtract(
    _ quaternionLeft: GLKQuaternion, _ quaternionRight: GLKQuaternion
) -> GLKQuaternion {
    GLKQuaternion(zip(quaternionLeft.array, quaternionRight.array).map { $0 - $1 })
}

/// The Hamilton product: the rotation `quaternionRight` followed by `quaternionLeft`.
public func GLKQuaternionMultiply(
    _ quaternionLeft: GLKQuaternion, _ quaternionRight: GLKQuaternion
) -> GLKQuaternion {
    let (a, b) = (quaternionLeft, quaternionRight)
    return GLKQuaternionMake(
        a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y,
        a.w * b.y + a.y * b.w + a.z * b.x - a.x * b.z,
        a.w * b.z + a.z * b.w + a.x * b.y - a.y * b.x,
        a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z
    )
}

public func GLKQuaternionLength(_ quaternion: GLKQuaternion) -> Float {
    quaternion.array.reduce(0) { $0 + $1 * $1 }.squareRoot()
}

/// The vector part negated.
public func GLKQuaternionConjugate(_ quaternion: GLKQuaternion) -> GLKQuaternion {
    GLKQuaternionMake(-quaternion.x, -quaternion.y, -quaternion.z, quaternion.w)
}

/// The multiplicative inverse: the conjugate over the squared length.
public func GLKQuaternionInvert(_ quaternion: GLKQuaternion) -> GLKQuaternion {
    let scale = 1 / quaternion.array.reduce(0) { $0 + $1 * $1 }
    return GLKQuaternion(GLKQuaternionConjugate(quaternion).array.map { $0 * scale })
}

public func GLKQuaternionNormalize(_ quaternion: GLKQuaternion) -> GLKQuaternion {
    let scale = 1 / GLKQuaternionLength(quaternion)
    return GLKQuaternion(quaternion.array.map { $0 * scale })
}

/// The vector rotated by the quaternion.
public func GLKQuaternionRotateVector3(_ quaternion: GLKQuaternion, _ vector: GLKVector3) -> GLKVector3 {
    let rotated = GLKQuaternionMultiply(
        GLKQuaternionMultiply(quaternion, GLKQuaternionMakeWithVector3(vector, 0)), GLKQuaternionInvert(quaternion)
    )
    return rotated.v
}

/// The vector's `x`, `y` and `z` rotated by the quaternion; `w` is kept.
public func GLKQuaternionRotateVector4(_ quaternion: GLKQuaternion, _ vector: GLKVector4) -> GLKVector4 {
    let rotated = GLKQuaternionRotateVector3(quaternion, GLKVector3Make(vector.x, vector.y, vector.z))
    return GLKVector4MakeWithVector3(rotated, vector.w)
}

/// Rotates each of the `vectorCount` vectors at `vectors`, in place.
public func GLKQuaternionRotateVector3Array(
    _ quaternion: GLKQuaternion, _ vectors: UnsafeMutablePointer<GLKVector3>, _ vectorCount: Int
) {
    for i in 0..<vectorCount { vectors[i] = GLKQuaternionRotateVector3(quaternion, vectors[i]) }
}

/// Rotates each of the `vectorCount` vectors at `vectors`, in place.
public func GLKQuaternionRotateVector4Array(
    _ quaternion: GLKQuaternion, _ vectors: UnsafeMutablePointer<GLKVector4>, _ vectorCount: Int
) {
    for i in 0..<vectorCount { vectors[i] = GLKQuaternionRotateVector4(quaternion, vectors[i]) }
}

/// The spherical interpolation `t` of the way from `quaternionStart` to `quaternionEnd`, along the shorter arc.
public func GLKQuaternionSlerp(
    _ quaternionStart: GLKQuaternion, _ quaternionEnd: GLKQuaternion, _ t: Float
) -> GLKQuaternion {
    let start = quaternionStart.array
    var end = quaternionEnd.array
    var cosine = zip(start, end).reduce(0) { $0 + $1.0 * $1.1 }
    if cosine < 0 {
        end = end.map { -$0 }
        cosine = -cosine
    }
    let (startWeight, endWeight): (Float, Float)
    if cosine > 0.9995 {
        // Nearly the same rotation: interpolate linearly, which sin's division would make unstable.
        (startWeight, endWeight) = (1 - t, t)
    } else {
        let angle = acos(cosine), sine = sin(angle)
        (startWeight, endWeight) = (sin((1 - t) * angle) / sine, sin(t * angle) / sine)
    }
    return GLKQuaternion(zip(start, end).map { $0 * startWeight + $1 * endWeight })
}
