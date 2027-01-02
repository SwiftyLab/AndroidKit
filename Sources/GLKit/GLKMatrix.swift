// GLKMatrix3 and GLKMatrix4: column-major, as OpenGL reads them, so `m[column * size + row]`.

#if canImport(Glibc)
import Glibc
#elseif canImport(Android)
import Android
#endif
import Foundation

// MARK: Helpers

/// The product of two column-major `size` x `size` matrices.
private func multiply(_ a: [Float], _ b: [Float], size n: Int) -> [Float] {
    var out = [Float](repeating: 0, count: n * n)
    for column in 0..<n {
        for row in 0..<n {
            var sum: Float = 0
            for k in 0..<n { sum += a[k * n + row] * b[column * n + k] }
            out[column * n + row] = sum
        }
    }
    return out
}

private func transpose(_ a: [Float], size n: Int) -> [Float] {
    var out = a
    for column in 0..<n {
        for row in 0..<n { out[row * n + column] = a[column * n + row] }
    }
    return out
}

/// The inverse by Gauss-Jordan elimination with partial pivoting, or nil when the matrix is singular.
private func invert(_ a: [Float], size n: Int) -> [Float]? {
    // Work in row-major doubles: `rows[r][c]`.
    var rows = (0..<n).map { r in (0..<n).map { c in Double(a[c * n + r]) } }
    var inverse = (0..<n).map { r in (0..<n).map { c in r == c ? 1.0 : 0.0 } }
    for column in 0..<n {
        var pivot = column
        for r in column..<n where abs(rows[r][column]) > abs(rows[pivot][column]) { pivot = r }
        guard abs(rows[pivot][column]) > 1e-12 else { return nil }
        rows.swapAt(column, pivot)
        inverse.swapAt(column, pivot)
        let scale = 1 / rows[column][column]
        for c in 0..<n {
            rows[column][c] *= scale
            inverse[column][c] *= scale
        }
        for r in 0..<n where r != column {
            let factor = rows[r][column]
            guard factor != 0 else { continue }
            for c in 0..<n {
                rows[r][c] -= factor * rows[column][c]
                inverse[r][c] -= factor * inverse[column][c]
            }
        }
    }
    var out = [Float](repeating: 0, count: n * n)
    for r in 0..<n {
        for c in 0..<n { out[c * n + r] = Float(inverse[r][c]) }
    }
    return out
}

/// The rotation by `radians` about the axis (`x`, `y`, `z`), normalized, as a column-major 3x3 matrix.
private func rotation3(_ radians: Float, _ x: Float, _ y: Float, _ z: Float) -> [Float] {
    let length = (x * x + y * y + z * z).squareRoot()
    let (ux, uy, uz) = length > 0 ? (x / length, y / length, z / length) : (x, y, z)
    let c = cos(radians), s = sin(radians), t = 1 - c
    return [
        c + ux * ux * t, uy * ux * t + uz * s, uz * ux * t - uy * s,
        ux * uy * t - uz * s, c + uy * uy * t, uz * uy * t + ux * s,
        ux * uz * t + uy * s, uy * uz * t - ux * s, c + uz * uz * t,
    ]
}

private func embed(_ m3: [Float]) -> [Float] {
    [m3[0], m3[1], m3[2], 0, m3[3], m3[4], m3[5], 0, m3[6], m3[7], m3[8], 0, 0, 0, 0, 1]
}

/// The column-major 3x3 rotation matrix of a quaternion, normalized first.
private func rotation3(_ quaternion: GLKQuaternion) -> [Float] {
    let q = GLKQuaternionNormalize(quaternion)
    let (x, y, z, w) = (q.x, q.y, q.z, q.w)
    return [
        1 - 2 * (y * y + z * z), 2 * (x * y + z * w), 2 * (x * z - y * w),
        2 * (x * y - z * w), 1 - 2 * (x * x + z * z), 2 * (y * z + x * w),
        2 * (x * z + y * w), 2 * (y * z - x * w), 1 - 2 * (x * x + y * y),
    ]
}

// MARK: GLKMatrix3

/// The 3x3 identity matrix.
public let GLKMatrix3Identity: GLKMatrix3 = GLKMatrix3([1, 0, 0, 0, 1, 0, 0, 0, 1])

/// A matrix from its elements in column-major order.
public func GLKMatrix3Make(
    _ m00: Float, _ m01: Float, _ m02: Float, _ m10: Float, _ m11: Float, _ m12: Float, _ m20: Float, _ m21: Float,
    _ m22: Float
) -> GLKMatrix3 {
    GLKMatrix3(m: (m00, m01, m02, m10, m11, m12, m20, m21, m22))
}

/// A matrix from its elements in row-major order.
public func GLKMatrix3MakeAndTranspose(
    _ m00: Float, _ m01: Float, _ m02: Float, _ m10: Float, _ m11: Float, _ m12: Float, _ m20: Float, _ m21: Float,
    _ m22: Float
) -> GLKMatrix3 {
    GLKMatrix3(m: (m00, m10, m20, m01, m11, m21, m02, m12, m22))
}

/// A matrix from 9 floats at `values`, in column-major order.
public func GLKMatrix3MakeWithArray(_ values: UnsafeMutablePointer<Float>!) -> GLKMatrix3 {
    GLKMatrix3((0..<9).map { values[$0] })
}

/// A matrix from 9 floats at `values`, in row-major order.
public func GLKMatrix3MakeWithArrayAndTranspose(_ values: UnsafeMutablePointer<Float>!) -> GLKMatrix3 {
    GLKMatrix3(transpose((0..<9).map { values[$0] }, size: 3))
}

public func GLKMatrix3MakeWithRows(_ row0: GLKVector3, _ row1: GLKVector3, _ row2: GLKVector3) -> GLKMatrix3 {
    GLKMatrix3(transpose(row0.array + row1.array + row2.array, size: 3))
}

public func GLKMatrix3MakeWithColumns(
    _ column0: GLKVector3, _ column1: GLKVector3, _ column2: GLKVector3
) -> GLKMatrix3 {
    GLKMatrix3(column0.array + column1.array + column2.array)
}

/// The rotation matrix of a quaternion, which is normalized first.
public func GLKMatrix3MakeWithQuaternion(_ quaternion: GLKQuaternion) -> GLKMatrix3 {
    GLKMatrix3(rotation3(quaternion))
}

public func GLKMatrix3MakeScale(_ sx: Float, _ sy: Float, _ sz: Float) -> GLKMatrix3 {
    GLKMatrix3([sx, 0, 0, 0, sy, 0, 0, 0, sz])
}

/// A rotation by `radians` about the axis (`x`, `y`, `z`), which is normalized first.
public func GLKMatrix3MakeRotation(_ radians: Float, _ x: Float, _ y: Float, _ z: Float) -> GLKMatrix3 {
    GLKMatrix3(rotation3(radians, x, y, z))
}

public func GLKMatrix3MakeXRotation(_ radians: Float) -> GLKMatrix3 { GLKMatrix3MakeRotation(radians, 1, 0, 0) }
public func GLKMatrix3MakeYRotation(_ radians: Float) -> GLKMatrix3 { GLKMatrix3MakeRotation(radians, 0, 1, 0) }
public func GLKMatrix3MakeZRotation(_ radians: Float) -> GLKMatrix3 { GLKMatrix3MakeRotation(radians, 0, 0, 1) }

/// The upper-left 2x2 matrix.
public func GLKMatrix3GetMatrix2(_ matrix: GLKMatrix3) -> GLKMatrix2 {
    GLKMatrix2(m: (matrix.m.0, matrix.m.1, matrix.m.3, matrix.m.4))
}

public func GLKMatrix3GetRow(_ matrix: GLKMatrix3, _ row: Int32) -> GLKVector3 {
    let a = matrix.array, r = Int(row)
    return GLKVector3([a[r], a[3 + r], a[6 + r]])
}

public func GLKMatrix3GetColumn(_ matrix: GLKMatrix3, _ column: Int32) -> GLKVector3 {
    let a = matrix.array, c = Int(column) * 3
    return GLKVector3(Array(a[c..<(c + 3)]))
}

/// The matrix with one row replaced.
public func GLKMatrix3SetRow(_ matrix: GLKMatrix3, _ row: Int32, _ vector: GLKVector3) -> GLKMatrix3 {
    var a = matrix.array
    for (i, value) in vector.array.enumerated() { a[i * 3 + Int(row)] = value }
    return GLKMatrix3(a)
}

/// The matrix with one column replaced.
public func GLKMatrix3SetColumn(_ matrix: GLKMatrix3, _ column: Int32, _ vector: GLKVector3) -> GLKMatrix3 {
    var a = matrix.array
    for (i, value) in vector.array.enumerated() { a[Int(column) * 3 + i] = value }
    return GLKMatrix3(a)
}

public func GLKMatrix3Transpose(_ matrix: GLKMatrix3) -> GLKMatrix3 {
    GLKMatrix3(transpose(matrix.array, size: 3))
}

/// The inverse, or the identity when the matrix has none. `isInvertible`, when given, says which.
public func GLKMatrix3Invert(_ matrix: GLKMatrix3, _ isInvertible: UnsafeMutablePointer<Bool>!) -> GLKMatrix3 {
    let inverse = invert(matrix.array, size: 3)
    isInvertible?.pointee = inverse != nil
    return inverse.map(GLKMatrix3.init) ?? GLKMatrix3Identity
}

/// The transpose of the inverse (a normal matrix), or the identity when the matrix has no inverse.
public func GLKMatrix3InvertAndTranspose(
    _ matrix: GLKMatrix3, _ isInvertible: UnsafeMutablePointer<Bool>!
) -> GLKMatrix3 {
    let inverse = invert(matrix.array, size: 3)
    isInvertible?.pointee = inverse != nil
    return inverse.map { GLKMatrix3(transpose($0, size: 3)) } ?? GLKMatrix3Identity
}

public func GLKMatrix3Multiply(_ matrixLeft: GLKMatrix3, _ matrixRight: GLKMatrix3) -> GLKMatrix3 {
    GLKMatrix3(multiply(matrixLeft.array, matrixRight.array, size: 3))
}

public func GLKMatrix3Add(_ matrixLeft: GLKMatrix3, _ matrixRight: GLKMatrix3) -> GLKMatrix3 {
    GLKMatrix3(zip(matrixLeft.array, matrixRight.array).map { $0 + $1 })
}

public func GLKMatrix3Subtract(_ matrixLeft: GLKMatrix3, _ matrixRight: GLKMatrix3) -> GLKMatrix3 {
    GLKMatrix3(zip(matrixLeft.array, matrixRight.array).map { $0 - $1 })
}

/// The matrix times a scale matrix.
public func GLKMatrix3Scale(_ matrix: GLKMatrix3, _ sx: Float, _ sy: Float, _ sz: Float) -> GLKMatrix3 {
    GLKMatrix3Multiply(matrix, GLKMatrix3MakeScale(sx, sy, sz))
}

public func GLKMatrix3ScaleWithVector3(_ matrix: GLKMatrix3, _ scaleVector: GLKVector3) -> GLKMatrix3 {
    GLKMatrix3Scale(matrix, scaleVector.x, scaleVector.y, scaleVector.z)
}

/// The matrix scaled by the vector's `x`, `y` and `z`; `w` is ignored.
public func GLKMatrix3ScaleWithVector4(_ matrix: GLKMatrix3, _ scaleVector: GLKVector4) -> GLKMatrix3 {
    GLKMatrix3Scale(matrix, scaleVector.x, scaleVector.y, scaleVector.z)
}

/// The matrix times a rotation matrix.
public func GLKMatrix3Rotate(_ matrix: GLKMatrix3, _ radians: Float, _ x: Float, _ y: Float, _ z: Float) -> GLKMatrix3 {
    GLKMatrix3Multiply(matrix, GLKMatrix3MakeRotation(radians, x, y, z))
}

public func GLKMatrix3RotateWithVector3(_ matrix: GLKMatrix3, _ radians: Float, _ axisVector: GLKVector3) -> GLKMatrix3 {
    GLKMatrix3Rotate(matrix, radians, axisVector.x, axisVector.y, axisVector.z)
}

public func GLKMatrix3RotateWithVector4(_ matrix: GLKMatrix3, _ radians: Float, _ axisVector: GLKVector4) -> GLKMatrix3 {
    GLKMatrix3Rotate(matrix, radians, axisVector.x, axisVector.y, axisVector.z)
}

public func GLKMatrix3RotateX(_ matrix: GLKMatrix3, _ radians: Float) -> GLKMatrix3 {
    GLKMatrix3Multiply(matrix, GLKMatrix3MakeXRotation(radians))
}

public func GLKMatrix3RotateY(_ matrix: GLKMatrix3, _ radians: Float) -> GLKMatrix3 {
    GLKMatrix3Multiply(matrix, GLKMatrix3MakeYRotation(radians))
}

public func GLKMatrix3RotateZ(_ matrix: GLKMatrix3, _ radians: Float) -> GLKMatrix3 {
    GLKMatrix3Multiply(matrix, GLKMatrix3MakeZRotation(radians))
}

public func GLKMatrix3MultiplyVector3(_ matrixLeft: GLKMatrix3, _ vectorRight: GLKVector3) -> GLKVector3 {
    GLKVector3(multiplyVector(matrixLeft.array, vectorRight.array, size: 3))
}

/// Multiplies each of the `vectorCount` vectors at `vectors` by the matrix, in place.
public func GLKMatrix3MultiplyVector3Array(
    _ matrix: GLKMatrix3, _ vectors: UnsafeMutablePointer<GLKVector3>, _ vectorCount: Int
) {
    for i in 0..<vectorCount { vectors[i] = GLKMatrix3MultiplyVector3(matrix, vectors[i]) }
}

private func multiplyVector(_ m: [Float], _ v: [Float], size n: Int) -> [Float] {
    (0..<n).map { row in (0..<n).reduce(0) { $0 + m[$1 * n + row] * v[$1] } }
}

// MARK: GLKMatrix4

/// The 4x4 identity matrix.
public let GLKMatrix4Identity: GLKMatrix4 = GLKMatrix4([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1])

/// A matrix from its elements in column-major order.
public func GLKMatrix4Make(
    _ m00: Float, _ m01: Float, _ m02: Float, _ m03: Float, _ m10: Float, _ m11: Float, _ m12: Float, _ m13: Float,
    _ m20: Float, _ m21: Float, _ m22: Float, _ m23: Float, _ m30: Float, _ m31: Float, _ m32: Float, _ m33: Float
) -> GLKMatrix4 {
    GLKMatrix4(m: (m00, m01, m02, m03, m10, m11, m12, m13, m20, m21, m22, m23, m30, m31, m32, m33))
}

/// A matrix from its elements in row-major order.
public func GLKMatrix4MakeAndTranspose(
    _ m00: Float, _ m01: Float, _ m02: Float, _ m03: Float, _ m10: Float, _ m11: Float, _ m12: Float, _ m13: Float,
    _ m20: Float, _ m21: Float, _ m22: Float, _ m23: Float, _ m30: Float, _ m31: Float, _ m32: Float, _ m33: Float
) -> GLKMatrix4 {
    GLKMatrix4(m: (m00, m10, m20, m30, m01, m11, m21, m31, m02, m12, m22, m32, m03, m13, m23, m33))
}

/// A matrix from 16 floats at `values`, in column-major order.
public func GLKMatrix4MakeWithArray(_ values: UnsafeMutablePointer<Float>!) -> GLKMatrix4 {
    GLKMatrix4((0..<16).map { values[$0] })
}

/// A matrix from 16 floats at `values`, in row-major order.
public func GLKMatrix4MakeWithArrayAndTranspose(_ values: UnsafeMutablePointer<Float>!) -> GLKMatrix4 {
    GLKMatrix4(transpose((0..<16).map { values[$0] }, size: 4))
}

public func GLKMatrix4MakeWithRows(
    _ row0: GLKVector4, _ row1: GLKVector4, _ row2: GLKVector4, _ row3: GLKVector4
) -> GLKMatrix4 {
    GLKMatrix4(transpose(row0.array + row1.array + row2.array + row3.array, size: 4))
}

public func GLKMatrix4MakeWithColumns(
    _ column0: GLKVector4, _ column1: GLKVector4, _ column2: GLKVector4, _ column3: GLKVector4
) -> GLKMatrix4 {
    GLKMatrix4(column0.array + column1.array + column2.array + column3.array)
}

/// The rotation matrix of a quaternion, which is normalized first.
public func GLKMatrix4MakeWithQuaternion(_ quaternion: GLKQuaternion) -> GLKMatrix4 {
    GLKMatrix4(embed(rotation3(quaternion)))
}

public func GLKMatrix4MakeTranslation(_ tx: Float, _ ty: Float, _ tz: Float) -> GLKMatrix4 {
    var matrix = GLKMatrix4Identity
    matrix.m30 = tx
    matrix.m31 = ty
    matrix.m32 = tz
    return matrix
}

public func GLKMatrix4MakeScale(_ sx: Float, _ sy: Float, _ sz: Float) -> GLKMatrix4 {
    GLKMatrix4([sx, 0, 0, 0, 0, sy, 0, 0, 0, 0, sz, 0, 0, 0, 0, 1])
}

/// A rotation by `radians` about the axis (`x`, `y`, `z`), which is normalized first.
public func GLKMatrix4MakeRotation(_ radians: Float, _ x: Float, _ y: Float, _ z: Float) -> GLKMatrix4 {
    GLKMatrix4(embed(rotation3(radians, x, y, z)))
}

public func GLKMatrix4MakeXRotation(_ radians: Float) -> GLKMatrix4 { GLKMatrix4MakeRotation(radians, 1, 0, 0) }
public func GLKMatrix4MakeYRotation(_ radians: Float) -> GLKMatrix4 { GLKMatrix4MakeRotation(radians, 0, 1, 0) }
public func GLKMatrix4MakeZRotation(_ radians: Float) -> GLKMatrix4 { GLKMatrix4MakeRotation(radians, 0, 0, 1) }

/// A perspective projection, as `gluPerspective` makes, with the field of view in radians.
public func GLKMatrix4MakePerspective(
    _ fovyRadians: Float, _ aspect: Float, _ nearZ: Float, _ farZ: Float
) -> GLKMatrix4 {
    let cotan = 1 / tan(fovyRadians / 2)
    return GLKMatrix4([
        cotan / aspect, 0, 0, 0,
        0, cotan, 0, 0,
        0, 0, (farZ + nearZ) / (nearZ - farZ), -1,
        0, 0, (2 * farZ * nearZ) / (nearZ - farZ), 0,
    ])
}

/// A perspective projection of the view frustum, as `glFrustum` makes.
public func GLKMatrix4MakeFrustum(
    _ left: Float, _ right: Float, _ bottom: Float, _ top: Float, _ nearZ: Float, _ farZ: Float
) -> GLKMatrix4 {
    let width = right - left, height = top - bottom, depth = farZ - nearZ
    return GLKMatrix4([
        2 * nearZ / width, 0, 0, 0,
        0, 2 * nearZ / height, 0, 0,
        (right + left) / width, (top + bottom) / height, -(farZ + nearZ) / depth, -1,
        0, 0, -2 * farZ * nearZ / depth, 0,
    ])
}

/// An orthographic projection, as `glOrtho` makes.
public func GLKMatrix4MakeOrtho(
    _ left: Float, _ right: Float, _ bottom: Float, _ top: Float, _ nearZ: Float, _ farZ: Float
) -> GLKMatrix4 {
    let width = right - left, height = top - bottom, depth = farZ - nearZ
    return GLKMatrix4([
        2 / width, 0, 0, 0,
        0, 2 / height, 0, 0,
        0, 0, -2 / depth, 0,
        -(right + left) / width, -(top + bottom) / height, -(farZ + nearZ) / depth, 1,
    ])
}

/// A viewing matrix for an eye at a point looking at `center`, as `gluLookAt` makes.
public func GLKMatrix4MakeLookAt(
    _ eyeX: Float, _ eyeY: Float, _ eyeZ: Float, _ centerX: Float, _ centerY: Float, _ centerZ: Float, _ upX: Float,
    _ upY: Float, _ upZ: Float
) -> GLKMatrix4 {
    let eye = GLKVector3Make(eyeX, eyeY, eyeZ)
    let n = GLKVector3Normalize(GLKVector3Subtract(eye, GLKVector3Make(centerX, centerY, centerZ)))
    let u = GLKVector3Normalize(GLKVector3CrossProduct(GLKVector3Make(upX, upY, upZ), n))
    let v = GLKVector3CrossProduct(n, u)
    return GLKMatrix4([
        u.x, v.x, n.x, 0,
        u.y, v.y, n.y, 0,
        u.z, v.z, n.z, 0,
        -GLKVector3DotProduct(u, eye), -GLKVector3DotProduct(v, eye), -GLKVector3DotProduct(n, eye), 1,
    ])
}

/// The upper-left 3x3 matrix.
public func GLKMatrix4GetMatrix3(_ matrix: GLKMatrix4) -> GLKMatrix3 {
    let a = matrix.array
    return GLKMatrix3([a[0], a[1], a[2], a[4], a[5], a[6], a[8], a[9], a[10]])
}

/// The upper-left 2x2 matrix.
public func GLKMatrix4GetMatrix2(_ matrix: GLKMatrix4) -> GLKMatrix2 {
    GLKMatrix2(m: (matrix.m.0, matrix.m.1, matrix.m.4, matrix.m.5))
}

public func GLKMatrix4GetRow(_ matrix: GLKMatrix4, _ row: Int32) -> GLKVector4 {
    let a = matrix.array, r = Int(row)
    return GLKVector4([a[r], a[4 + r], a[8 + r], a[12 + r]])
}

public func GLKMatrix4GetColumn(_ matrix: GLKMatrix4, _ column: Int32) -> GLKVector4 {
    let a = matrix.array, c = Int(column) * 4
    return GLKVector4(Array(a[c..<(c + 4)]))
}

/// The matrix with one row replaced.
public func GLKMatrix4SetRow(_ matrix: GLKMatrix4, _ row: Int32, _ vector: GLKVector4) -> GLKMatrix4 {
    var a = matrix.array
    for (i, value) in vector.array.enumerated() { a[i * 4 + Int(row)] = value }
    return GLKMatrix4(a)
}

/// The matrix with one column replaced.
public func GLKMatrix4SetColumn(_ matrix: GLKMatrix4, _ column: Int32, _ vector: GLKVector4) -> GLKMatrix4 {
    var a = matrix.array
    for (i, value) in vector.array.enumerated() { a[Int(column) * 4 + i] = value }
    return GLKMatrix4(a)
}

public func GLKMatrix4Transpose(_ matrix: GLKMatrix4) -> GLKMatrix4 {
    GLKMatrix4(transpose(matrix.array, size: 4))
}

/// The inverse, or the identity when the matrix has none. `isInvertible`, when given, says which.
public func GLKMatrix4Invert(_ matrix: GLKMatrix4, _ isInvertible: UnsafeMutablePointer<Bool>?) -> GLKMatrix4 {
    let inverse = invert(matrix.array, size: 4)
    isInvertible?.pointee = inverse != nil
    return inverse.map(GLKMatrix4.init) ?? GLKMatrix4Identity
}

/// The transpose of the inverse, or the identity when the matrix has no inverse.
public func GLKMatrix4InvertAndTranspose(
    _ matrix: GLKMatrix4, _ isInvertible: UnsafeMutablePointer<Bool>?
) -> GLKMatrix4 {
    let inverse = invert(matrix.array, size: 4)
    isInvertible?.pointee = inverse != nil
    return inverse.map { GLKMatrix4(transpose($0, size: 4)) } ?? GLKMatrix4Identity
}

public func GLKMatrix4Multiply(_ matrixLeft: GLKMatrix4, _ matrixRight: GLKMatrix4) -> GLKMatrix4 {
    GLKMatrix4(multiply(matrixLeft.array, matrixRight.array, size: 4))
}

public func GLKMatrix4Add(_ matrixLeft: GLKMatrix4, _ matrixRight: GLKMatrix4) -> GLKMatrix4 {
    GLKMatrix4(zip(matrixLeft.array, matrixRight.array).map { $0 + $1 })
}

public func GLKMatrix4Subtract(_ matrixLeft: GLKMatrix4, _ matrixRight: GLKMatrix4) -> GLKMatrix4 {
    GLKMatrix4(zip(matrixLeft.array, matrixRight.array).map { $0 - $1 })
}

/// The matrix times a translation matrix.
public func GLKMatrix4Translate(_ matrix: GLKMatrix4, _ tx: Float, _ ty: Float, _ tz: Float) -> GLKMatrix4 {
    GLKMatrix4Multiply(matrix, GLKMatrix4MakeTranslation(tx, ty, tz))
}

public func GLKMatrix4TranslateWithVector3(_ matrix: GLKMatrix4, _ translationVector: GLKVector3) -> GLKMatrix4 {
    GLKMatrix4Translate(matrix, translationVector.x, translationVector.y, translationVector.z)
}

/// The matrix translated by the vector's `x`, `y` and `z`; `w` is ignored.
public func GLKMatrix4TranslateWithVector4(_ matrix: GLKMatrix4, _ translationVector: GLKVector4) -> GLKMatrix4 {
    GLKMatrix4Translate(matrix, translationVector.x, translationVector.y, translationVector.z)
}

/// The matrix times a scale matrix.
public func GLKMatrix4Scale(_ matrix: GLKMatrix4, _ sx: Float, _ sy: Float, _ sz: Float) -> GLKMatrix4 {
    GLKMatrix4Multiply(matrix, GLKMatrix4MakeScale(sx, sy, sz))
}

public func GLKMatrix4ScaleWithVector3(_ matrix: GLKMatrix4, _ scaleVector: GLKVector3) -> GLKMatrix4 {
    GLKMatrix4Scale(matrix, scaleVector.x, scaleVector.y, scaleVector.z)
}

public func GLKMatrix4ScaleWithVector4(_ matrix: GLKMatrix4, _ scaleVector: GLKVector4) -> GLKMatrix4 {
    GLKMatrix4Scale(matrix, scaleVector.x, scaleVector.y, scaleVector.z)
}

/// The matrix times a rotation matrix.
public func GLKMatrix4Rotate(_ matrix: GLKMatrix4, _ radians: Float, _ x: Float, _ y: Float, _ z: Float) -> GLKMatrix4 {
    GLKMatrix4Multiply(matrix, GLKMatrix4MakeRotation(radians, x, y, z))
}

public func GLKMatrix4RotateWithVector3(_ matrix: GLKMatrix4, _ radians: Float, _ axisVector: GLKVector3) -> GLKMatrix4 {
    GLKMatrix4Rotate(matrix, radians, axisVector.x, axisVector.y, axisVector.z)
}

public func GLKMatrix4RotateWithVector4(_ matrix: GLKMatrix4, _ radians: Float, _ axisVector: GLKVector4) -> GLKMatrix4 {
    GLKMatrix4Rotate(matrix, radians, axisVector.x, axisVector.y, axisVector.z)
}

public func GLKMatrix4RotateX(_ matrix: GLKMatrix4, _ radians: Float) -> GLKMatrix4 {
    GLKMatrix4Multiply(matrix, GLKMatrix4MakeXRotation(radians))
}

public func GLKMatrix4RotateY(_ matrix: GLKMatrix4, _ radians: Float) -> GLKMatrix4 {
    GLKMatrix4Multiply(matrix, GLKMatrix4MakeYRotation(radians))
}

public func GLKMatrix4RotateZ(_ matrix: GLKMatrix4, _ radians: Float) -> GLKMatrix4 {
    GLKMatrix4Multiply(matrix, GLKMatrix4MakeZRotation(radians))
}

/// The vector times the upper-left 3x3 matrix: a direction, which translation doesn't move.
public func GLKMatrix4MultiplyVector3(_ matrixLeft: GLKMatrix4, _ vectorRight: GLKVector3) -> GLKVector3 {
    GLKMatrix3MultiplyVector3(GLKMatrix4GetMatrix3(matrixLeft), vectorRight)
}

/// The vector, as a point with `w` 1, times the matrix; the result's `w` is dropped.
public func GLKMatrix4MultiplyVector3WithTranslation(
    _ matrixLeft: GLKMatrix4, _ vectorRight: GLKVector3
) -> GLKVector3 {
    let v = GLKMatrix4MultiplyVector4(matrixLeft, GLKVector4MakeWithVector3(vectorRight, 1))
    return GLKVector3Make(v.x, v.y, v.z)
}

/// The vector, as a point with `w` 1, times the matrix and divided by the result's `w`.
public func GLKMatrix4MultiplyAndProjectVector3(_ matrixLeft: GLKMatrix4, _ vectorRight: GLKVector3) -> GLKVector3 {
    let v = GLKMatrix4MultiplyVector4(matrixLeft, GLKVector4MakeWithVector3(vectorRight, 1))
    return GLKVector3MultiplyScalar(GLKVector3Make(v.x, v.y, v.z), 1 / v.w)
}

public func GLKMatrix4MultiplyVector4(_ matrixLeft: GLKMatrix4, _ vectorRight: GLKVector4) -> GLKVector4 {
    GLKVector4(multiplyVector(matrixLeft.array, vectorRight.array, size: 4))
}

/// `GLKMatrix4MultiplyVector3` on each of the `vectorCount` vectors at `vectors`, in place.
public func GLKMatrix4MultiplyVector3Array(
    _ matrix: GLKMatrix4, _ vectors: UnsafeMutablePointer<GLKVector3>, _ vectorCount: Int
) {
    for i in 0..<vectorCount { vectors[i] = GLKMatrix4MultiplyVector3(matrix, vectors[i]) }
}

/// `GLKMatrix4MultiplyVector3WithTranslation` on each of the `vectorCount` vectors at `vectors`, in place.
public func GLKMatrix4MultiplyVector3ArrayWithTranslation(
    _ matrix: GLKMatrix4, _ vectors: UnsafeMutablePointer<GLKVector3>, _ vectorCount: Int
) {
    for i in 0..<vectorCount { vectors[i] = GLKMatrix4MultiplyVector3WithTranslation(matrix, vectors[i]) }
}

/// `GLKMatrix4MultiplyAndProjectVector3` on each of the `vectorCount` vectors at `vectors`, in place.
public func GLKMatrix4MultiplyAndProjectVector3Array(
    _ matrix: GLKMatrix4, _ vectors: UnsafeMutablePointer<GLKVector3>, _ vectorCount: Int
) {
    for i in 0..<vectorCount { vectors[i] = GLKMatrix4MultiplyAndProjectVector3(matrix, vectors[i]) }
}

/// `GLKMatrix4MultiplyVector4` on each of the `vectorCount` vectors at `vectors`, in place.
public func GLKMatrix4MultiplyVector4Array(
    _ matrix: GLKMatrix4, _ vectors: UnsafeMutablePointer<GLKVector4>, _ vectorCount: Int
) {
    for i in 0..<vectorCount { vectors[i] = GLKMatrix4MultiplyVector4(matrix, vectors[i]) }
}
