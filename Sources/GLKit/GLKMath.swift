// `import GLKit` for its math: the scalar helpers here, the vector, matrix and quaternion types and functions in
// the other files, and GLKMatrixStack. They are plain Swift and work the same on Android. GLKView, GLKViewController
// and the texture loader draw with OpenGL ES over EGL (the OpenGLES module); the ModelIO meshes are unavailable.

import Foundation

/// `degrees` in radians.
@inlinable public func GLKMathDegreesToRadians(_ degrees: Float) -> Float { degrees * (Float.pi / 180) }

/// `radians` in degrees.
@inlinable public func GLKMathRadiansToDegrees(_ radians: Float) -> Float { radians * (180 / Float.pi) }

/// Where `object` lands in the window: through the model and projection matrices to normalized device coordinates,
/// then into `viewport` (x, y, width, height), with the depth from 0 to 1.
public func GLKMathProject(
    _ object: GLKVector3, _ model: GLKMatrix4, _ projection: GLKMatrix4, _ viewport: UnsafeMutablePointer<Int32>
) -> GLKVector3 {
    let clip = GLKMatrix4MultiplyVector4(
        GLKMatrix4Multiply(projection, model), GLKVector4MakeWithVector3(object, 1)
    )
    let ndc = GLKVector3MultiplyScalar(GLKVector3Make(clip.x, clip.y, clip.z), 1 / clip.w)
    return GLKVector3Make(
        Float(viewport[0]) + Float(viewport[2]) * (ndc.x + 1) / 2,
        Float(viewport[1]) + Float(viewport[3]) * (ndc.y + 1) / 2,
        (ndc.z + 1) / 2
    )
}

/// The object point that `GLKMathProject` maps to `window`. `success`, when given, is false when the matrices
/// have no inverse.
public func GLKMathUnproject(
    _ window: GLKVector3, _ model: GLKMatrix4, _ projection: GLKMatrix4, _ viewport: UnsafeMutablePointer<Int32>,
    _ success: UnsafeMutablePointer<Bool>?
) -> GLKVector3 {
    var invertible = false
    let inverse = GLKMatrix4Invert(GLKMatrix4Multiply(projection, model), &invertible)
    let ndc = GLKVector4Make(
        (window.x - Float(viewport[0])) / Float(viewport[2]) * 2 - 1,
        (window.y - Float(viewport[1])) / Float(viewport[3]) * 2 - 1,
        window.z * 2 - 1,
        1
    )
    let point = GLKMatrix4MultiplyVector4(inverse, ndc)
    guard invertible, point.w != 0 else {
        success?.pointee = false
        return GLKVector3Make(0, 0, 0)
    }
    success?.pointee = true
    return GLKVector3MultiplyScalar(GLKVector3Make(point.x, point.y, point.z), 1 / point.w)
}

// MARK: Descriptions

private func describe(_ values: [Float]) -> String {
    "{" + values.map { String(format: "%f", $0) }.joined(separator: ", ") + "}"
}

private func describeColumns(_ values: [Float], size: Int) -> String {
    "{" + stride(from: 0, to: values.count, by: size).map { describe(Array(values[$0..<($0 + size)])) }
        .joined(separator: ", ") + "}"
}

/// The vector as `{x, y}`.
public func NSStringFromGLKVector2(_ vector: GLKVector2) -> String { describe(vector.array) }
/// The vector as `{x, y, z}`.
public func NSStringFromGLKVector3(_ vector: GLKVector3) -> String { describe(vector.array) }
/// The vector as `{x, y, z, w}`.
public func NSStringFromGLKVector4(_ vector: GLKVector4) -> String { describe(vector.array) }
/// The quaternion as `{x, y, z, w}`.
public func NSStringFromGLKQuaternion(_ quaternion: GLKQuaternion) -> String { describe(quaternion.array) }
/// The matrix as its columns: `{{m00, m01}, {m10, m11}}`.
public func NSStringFromGLKMatrix2(_ matrix: GLKMatrix2) -> String { describeColumns(matrix.array, size: 2) }
/// The matrix as its columns, `{{m00, m01, m02}, ...}`.
public func NSStringFromGLKMatrix3(_ matrix: GLKMatrix3) -> String { describeColumns(matrix.array, size: 3) }
/// The matrix as its columns, `{{m00, m01, m02, m03}, ...}`.
public func NSStringFromGLKMatrix4(_ matrix: GLKMatrix4) -> String { describeColumns(matrix.array, size: 4) }
