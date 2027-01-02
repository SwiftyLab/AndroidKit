// GLKMatrixStack: a stack of 4x4 matrices, as OpenGL ES 1's matrix modes kept, for building transforms from a
// scene's hierarchy. A Core Foundation type on iOS; a Swift class here, made with GLKMatrixStackCreate.

import CoreGraphics
import Foundation

/// A Core Foundation type's number, from the `Get...TypeID()` functions.
public typealias CFTypeID = UInt

/// A stack of 4x4 matrices whose top is the current transform. It starts with the identity.
public final class GLKMatrixStack {
    fileprivate var matrices: [GLKMatrix4] = [GLKMatrix4Identity]

    fileprivate init() {}

    fileprivate var top: GLKMatrix4 {
        get { matrices[matrices.count - 1] }
        set { matrices[matrices.count - 1] = newValue }
    }
}

/// A new stack holding the identity matrix, retained for the caller (`takeRetainedValue()` it). The allocator is
/// ignored.
public func GLKMatrixStackCreate(_ alloc: CFAllocator?) -> Unmanaged<GLKMatrixStack>? {
    Unmanaged.passRetained(GLKMatrixStack())
}

/// The type identifier of matrix stacks: AndroidKit's own number, the same in every process.
public func GLKMatrixStackGetTypeID() -> CFTypeID { 0x61C0_0001 }

/// Pushes a copy of the top matrix.
public func GLKMatrixStackPush(_ stack: GLKMatrixStack) { stack.matrices.append(stack.top) }

/// Pops the top matrix. The last one stays.
public func GLKMatrixStackPop(_ stack: GLKMatrixStack) {
    if stack.matrices.count > 1 { stack.matrices.removeLast() }
}

/// How many matrices the stack holds.
public func GLKMatrixStackSize(_ stack: GLKMatrixStack) -> Int32 { Int32(stack.matrices.count) }

/// Replaces the top matrix.
public func GLKMatrixStackLoadMatrix4(_ stack: GLKMatrixStack, _ matrix: GLKMatrix4) { stack.top = matrix }

public func GLKMatrixStackGetMatrix4(_ stack: GLKMatrixStack) -> GLKMatrix4 { stack.top }
public func GLKMatrixStackGetMatrix3(_ stack: GLKMatrixStack) -> GLKMatrix3 { GLKMatrix4GetMatrix3(stack.top) }
public func GLKMatrixStackGetMatrix2(_ stack: GLKMatrixStack) -> GLKMatrix2 { GLKMatrix4GetMatrix2(stack.top) }

public func GLKMatrixStackGetMatrix4Inverse(_ stack: GLKMatrixStack) -> GLKMatrix4 {
    GLKMatrix4Invert(stack.top, nil)
}

public func GLKMatrixStackGetMatrix4InverseTranspose(_ stack: GLKMatrixStack) -> GLKMatrix4 {
    GLKMatrix4InvertAndTranspose(stack.top, nil)
}

public func GLKMatrixStackGetMatrix3Inverse(_ stack: GLKMatrixStack) -> GLKMatrix3 {
    GLKMatrix3Invert(GLKMatrix4GetMatrix3(stack.top), nil)
}

/// The normal matrix of the top matrix.
public func GLKMatrixStackGetMatrix3InverseTranspose(_ stack: GLKMatrixStack) -> GLKMatrix3 {
    GLKMatrix3InvertAndTranspose(GLKMatrix4GetMatrix3(stack.top), nil)
}

/// Multiplies the top matrix by `matrix` on the right.
public func GLKMatrixStackMultiplyMatrix4(_ stack: GLKMatrixStack, _ matrix: GLKMatrix4) {
    stack.top = GLKMatrix4Multiply(stack.top, matrix)
}

/// Multiplies the top of `stackLeft` by the top of `stackRight`, into `stackLeft`.
public func GLKMatrixStackMultiplyMatrixStack(_ stackLeft: GLKMatrixStack, _ stackRight: GLKMatrixStack) {
    stackLeft.top = GLKMatrix4Multiply(stackLeft.top, stackRight.top)
}

public func GLKMatrixStackTranslate(_ stack: GLKMatrixStack, _ tx: Float, _ ty: Float, _ tz: Float) {
    stack.top = GLKMatrix4Translate(stack.top, tx, ty, tz)
}

public func GLKMatrixStackTranslateWithVector3(_ stack: GLKMatrixStack, _ translationVector: GLKVector3) {
    stack.top = GLKMatrix4TranslateWithVector3(stack.top, translationVector)
}

public func GLKMatrixStackTranslateWithVector4(_ stack: GLKMatrixStack, _ translationVector: GLKVector4) {
    stack.top = GLKMatrix4TranslateWithVector4(stack.top, translationVector)
}

public func GLKMatrixStackScale(_ stack: GLKMatrixStack, _ sx: Float, _ sy: Float, _ sz: Float) {
    stack.top = GLKMatrix4Scale(stack.top, sx, sy, sz)
}

public func GLKMatrixStackScaleWithVector3(_ stack: GLKMatrixStack, _ scaleVector: GLKVector3) {
    stack.top = GLKMatrix4ScaleWithVector3(stack.top, scaleVector)
}

public func GLKMatrixStackScaleWithVector4(_ stack: GLKMatrixStack, _ scaleVector: GLKVector4) {
    stack.top = GLKMatrix4ScaleWithVector4(stack.top, scaleVector)
}

public func GLKMatrixStackRotate(_ stack: GLKMatrixStack, _ radians: Float, _ x: Float, _ y: Float, _ z: Float) {
    stack.top = GLKMatrix4Rotate(stack.top, radians, x, y, z)
}

public func GLKMatrixStackRotateWithVector3(_ stack: GLKMatrixStack, _ radians: Float, _ axisVector: GLKVector3) {
    stack.top = GLKMatrix4RotateWithVector3(stack.top, radians, axisVector)
}

public func GLKMatrixStackRotateWithVector4(_ stack: GLKMatrixStack, _ radians: Float, _ axisVector: GLKVector4) {
    stack.top = GLKMatrix4RotateWithVector4(stack.top, radians, axisVector)
}

public func GLKMatrixStackRotateX(_ stack: GLKMatrixStack, _ radians: Float) {
    stack.top = GLKMatrix4RotateX(stack.top, radians)
}

public func GLKMatrixStackRotateY(_ stack: GLKMatrixStack, _ radians: Float) {
    stack.top = GLKMatrix4RotateY(stack.top, radians)
}

public func GLKMatrixStackRotateZ(_ stack: GLKMatrixStack, _ radians: Float) {
    stack.top = GLKMatrix4RotateZ(stack.top, radians)
}
