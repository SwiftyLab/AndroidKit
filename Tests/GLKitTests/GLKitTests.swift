import GLKit
import Testing

private func close(_ a: Float, _ b: Float, _ tolerance: Float = 1e-4) -> Bool { abs(a - b) <= tolerance }

private func close(_ a: GLKVector3, _ b: GLKVector3, _ tolerance: Float = 1e-4) -> Bool {
    close(a.x, b.x, tolerance) && close(a.y, b.y, tolerance) && close(a.z, b.z, tolerance)
}

private func close(_ a: GLKMatrix4, _ b: GLKMatrix4, _ tolerance: Float = 1e-4) -> Bool {
    (0..<4).allSatisfy { column in
        let (x, y) = (GLKMatrix4GetColumn(a, Int32(column)), GLKMatrix4GetColumn(b, Int32(column)))
        return close(x.x, y.x, tolerance) && close(x.y, y.y, tolerance) && close(x.z, y.z, tolerance)
            && close(x.w, y.w, tolerance)
    }
}

@Suite struct GLKitTests {
    @Test func degreesAndRadians() {
        #expect(abs(GLKMathDegreesToRadians(180) - Float.pi) < 1e-6)
        #expect(abs(GLKMathRadiansToDegrees(Float.pi / 2) - 90) < 1e-4)
        // As iOS code calls them, converting from and to Double.
        let latitude = 51.5
        let back = Double(GLKMathRadiansToDegrees(GLKMathDegreesToRadians(Float(latitude))))
        #expect(abs(back - latitude) < 1e-4)
    }

    @Test func vectorFieldsShareStorage() {
        var color = GLKVector4Make(0.1, 0.2, 0.3, 1)
        #expect(color.r == color.x && color.a == 1 && color.q == 1)
        color.g = 0.5
        #expect(color.v.1 == 0.5 && color.y == 0.5 && color.t == 0.5)
        var point = GLKVector2Make(3, 4)
        point.s = 6
        #expect(point.x == 6 && point.t == 4)
        var values: [Float] = [1, 2, 3]
        let v = values.withUnsafeMutableBufferPointer { GLKVector3MakeWithArray($0.baseAddress) }
        #expect(v.z == 3 && v.b == 3 && v.p == 3)
    }

    @Test func vectorArithmetic() {
        let a = GLKVector3Make(1, 2, 3), b = GLKVector3Make(4, 5, 6)
        #expect(GLKVector3DotProduct(a, b) == 32)
        #expect(close(GLKVector3CrossProduct(GLKVector3Make(1, 0, 0), GLKVector3Make(0, 1, 0)), GLKVector3Make(0, 0, 1)))
        #expect(close(GLKVector3Length(GLKVector3Make(3, 4, 0)), 5))
        #expect(close(GLKVector3Distance(a, b), Float(27).squareRoot()))
        #expect(close(GLKVector3Normalize(GLKVector3Make(0, 0, 9)), GLKVector3Make(0, 0, 1)))
        #expect(close(GLKVector3Lerp(a, b, 0.5), GLKVector3Make(2.5, 3.5, 4.5)))
        #expect(close(GLKVector3Project(GLKVector3Make(2, 3, 0), GLKVector3Make(1, 0, 0)), GLKVector3Make(2, 0, 0)))
        #expect(GLKVector3AllEqualToVector3(GLKVector3Add(a, b), GLKVector3Make(5, 7, 9)))
        #expect(GLKVector3AllGreaterThanVector3(b, a))
        #expect(!GLKVector3AllGreaterThanScalar(a, 1))
        #expect(GLKVector3AllGreaterThanOrEqualToScalar(a, 1))
        #expect(GLKVector3AllEqualToScalar(GLKVector3MultiplyScalar(GLKVector3Make(1, 1, 1), 2), 2))
        #expect(GLKVector3AllEqualToVector3(GLKVector3Maximum(a, GLKVector3Make(9, 0, 3)), GLKVector3Make(9, 2, 3)))
        #expect(GLKVector2Length(GLKVector2Subtract(GLKVector2Make(4, 7), GLKVector2Make(1, 3))) == 5)
        let w = GLKVector4CrossProduct(GLKVector4Make(0, 1, 0, 7), GLKVector4Make(0, 0, 1, 7))
        #expect(w.x == 1 && w.w == 0)
        #expect(GLKVector4MakeWithVector3(a, 9).w == 9)
        #expect(GLKVector4AllEqualToVector4(GLKVector4Negate(GLKVector4Make(1, -2, 3, 0)), GLKVector4Make(-1, 2, -3, 0)))
    }

    @Test func matricesAreColumnMajor() {
        let translation = GLKMatrix4MakeTranslation(1, 2, 3)
        #expect(translation.m30 == 1 && translation.m.13 == 2 && translation.m32 == 3)
        let row = GLKMatrix4GetRow(translation, 0)
        #expect(row.x == 1 && row.w == 1)
        let moved = GLKMatrix4MultiplyVector3WithTranslation(translation, GLKVector3Make(1, 1, 1))
        #expect(close(moved, GLKVector3Make(2, 3, 4)))
        // Directions ignore translation.
        #expect(close(GLKMatrix4MultiplyVector3(translation, GLKVector3Make(1, 1, 1)), GLKVector3Make(1, 1, 1)))
        let rowMajor = GLKMatrix4MakeAndTranspose(1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16)
        #expect(GLKMatrix4GetRow(rowMajor, 0).y == 2)
        #expect(close(GLKMatrix4Transpose(rowMajor), GLKMatrix4Make(1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16)))
        let columns = GLKMatrix4MakeWithColumns(
            GLKVector4Make(1, 0, 0, 0), GLKVector4Make(0, 1, 0, 0), GLKVector4Make(0, 0, 1, 0), GLKVector4Make(5, 6, 7, 1)
        )
        #expect(close(columns, GLKMatrix4MakeTranslation(5, 6, 7)))
        #expect(close(GLKMatrix4SetColumn(GLKMatrix4Identity, 3, GLKVector4Make(5, 6, 7, 1)), columns))
    }

    @Test func rotationsAndProducts() {
        let quarterTurn = GLKMatrix4MakeZRotation(GLKMathDegreesToRadians(90))
        #expect(close(GLKMatrix4MultiplyVector3(quarterTurn, GLKVector3Make(1, 0, 0)), GLKVector3Make(0, 1, 0)))
        let axis = GLKMatrix4MakeRotation(GLKMathDegreesToRadians(90), 0, 0, 5)
        #expect(close(axis, quarterTurn))
        // Translate, then rotate: the rotation applies to the point first.
        let model = GLKMatrix4RotateZ(GLKMatrix4MakeTranslation(10, 0, 0), GLKMathDegreesToRadians(90))
        #expect(close(GLKMatrix4MultiplyVector3WithTranslation(model, GLKVector3Make(1, 0, 0)), GLKVector3Make(10, 1, 0)))
        let scaled = GLKMatrix4Scale(GLKMatrix4Identity, 2, 3, 4)
        #expect(close(GLKMatrix4MultiplyVector3(scaled, GLKVector3Make(1, 1, 1)), GLKVector3Make(2, 3, 4)))
        let m3 = GLKMatrix3RotateX(GLKMatrix3Identity, Float.pi)
        let flipped = GLKMatrix3MultiplyVector3(m3, GLKVector3Make(0, 1, 0))
        #expect(close(flipped, GLKVector3Make(0, -1, 0)))
        #expect(GLKMatrix3GetMatrix2(GLKMatrix3MakeScale(2, 3, 4)).m11 == 3)
    }

    @Test func inverses() {
        let model = GLKMatrix4Rotate(GLKMatrix4MakeTranslation(1, 2, 3), 0.7, 1, 1, 0)
        var invertible = false
        let inverse = GLKMatrix4Invert(model, &invertible)
        #expect(invertible)
        #expect(close(GLKMatrix4Multiply(model, inverse), GLKMatrix4Identity))
        let singular = GLKMatrix4MakeScale(1, 0, 1)
        #expect(close(GLKMatrix4Invert(singular, &invertible), GLKMatrix4Identity))
        #expect(!invertible)
        let normal = GLKMatrix3InvertAndTranspose(GLKMatrix3MakeScale(2, 4, 8), &invertible)
        #expect(invertible && close(normal.m11, 0.25))
    }

    @Test func projections() {
        let projection = GLKMatrix4MakePerspective(GLKMathDegreesToRadians(90), 1, 1, 100)
        let onNearPlane = GLKMatrix4MultiplyAndProjectVector3(projection, GLKVector3Make(0, 0, -1))
        #expect(close(onNearPlane.z, -1))
        let ortho = GLKMatrix4MakeOrtho(0, 200, 0, 100, -1, 1)
        #expect(close(GLKMatrix4MultiplyAndProjectVector3(ortho, GLKVector3Make(200, 100, 0)), GLKVector3Make(1, 1, 0)))
        let frustum = GLKMatrix4MakeFrustum(-1, 1, -1, 1, 1, 100)
        #expect(close(frustum, projection))
        let view = GLKMatrix4MakeLookAt(0, 0, 5, 0, 0, 0, 0, 1, 0)
        #expect(close(GLKMatrix4MultiplyVector3WithTranslation(view, GLKVector3Make(0, 0, 0)), GLKVector3Make(0, 0, -5)))

        var viewport: [Int32] = [0, 0, 320, 480]
        let model = GLKMatrix4MakeTranslation(0, 0, -10)
        let window = GLKMathProject(GLKVector3Make(1, 2, 0), model, projection, &viewport)
        var success = false
        let back = GLKMathUnproject(window, model, projection, &viewport, &success)
        #expect(success)
        #expect(close(back, GLKVector3Make(1, 2, 0), 1e-3))
        #expect(close(GLKMathProject(GLKVector3Make(0, 0, 0), model, projection, &viewport).x, 160))
    }

    @Test func quaternions() {
        let turn = GLKQuaternionMakeWithAngleAndAxis(GLKMathDegreesToRadians(90), 0, 0, 1)
        #expect(close(GLKQuaternionLength(turn), 1))
        #expect(close(GLKQuaternionRotateVector3(turn, GLKVector3Make(1, 0, 0)), GLKVector3Make(0, 1, 0)))
        #expect(close(GLKQuaternionAngle(turn), GLKMathDegreesToRadians(90)))
        #expect(close(GLKQuaternionAxis(turn), GLKVector3Make(0, 0, 1)))
        let matrix = GLKMatrix4MakeWithQuaternion(turn)
        #expect(close(matrix, GLKMatrix4MakeZRotation(GLKMathDegreesToRadians(90))))
        let back = GLKQuaternionMakeWithMatrix4(matrix)
        #expect(close(back.z, turn.z) && close(back.w, turn.w))
        let twice = GLKQuaternionMultiply(turn, turn)
        #expect(close(GLKQuaternionRotateVector3(twice, GLKVector3Make(1, 0, 0)), GLKVector3Make(-1, 0, 0)))
        let identity = GLKQuaternionMultiply(turn, GLKQuaternionInvert(turn))
        #expect(close(identity.w, 1) && close(identity.z, 0))
        let halfway = GLKQuaternionSlerp(GLKQuaternionIdentity, turn, 0.5)
        #expect(close(GLKQuaternionAngle(halfway), GLKMathDegreesToRadians(45)))
        #expect(GLKQuaternionConjugate(turn).z == -turn.z)
        #expect(close(GLKQuaternionNormalize(GLKQuaternionMake(0, 0, 0, 3)).w, 1))
        #expect(turn.v.z == turn.z && turn.s == turn.w)
    }

    @Test func vectorArraysInPlace() {
        var points = [GLKVector3Make(1, 0, 0), GLKVector3Make(0, 1, 0)]
        points.withUnsafeMutableBufferPointer {
            GLKMatrix4MultiplyVector3ArrayWithTranslation(GLKMatrix4MakeTranslation(0, 0, 1), $0.baseAddress!, $0.count)
        }
        #expect(close(points[1], GLKVector3Make(0, 1, 1)))
        points.withUnsafeMutableBufferPointer {
            GLKQuaternionRotateVector3Array(
                GLKQuaternionMakeWithAngleAndAxis(Float.pi, 0, 0, 1), $0.baseAddress!, $0.count
            )
        }
        #expect(close(points[0], GLKVector3Make(-1, 0, 1)))
    }

    @Test func matrixStack() {
        let stack = GLKMatrixStackCreate(kCFAllocatorDefault)!.takeRetainedValue()
        #expect(GLKMatrixStackSize(stack) == 1)
        #expect(close(GLKMatrixStackGetMatrix4(stack), GLKMatrix4Identity))
        GLKMatrixStackTranslate(stack, 0, 0, -5)
        GLKMatrixStackPush(stack)
        GLKMatrixStackScale(stack, 2, 2, 2)
        #expect(GLKMatrixStackSize(stack) == 2)
        let point = GLKMatrix4MultiplyVector3WithTranslation(GLKMatrixStackGetMatrix4(stack), GLKVector3Make(1, 0, 0))
        #expect(close(point, GLKVector3Make(2, 0, -5)))
        #expect(close(GLKMatrixStackGetMatrix3InverseTranspose(stack).m00, 0.5))
        GLKMatrixStackPop(stack)
        #expect(close(GLKMatrixStackGetMatrix4(stack), GLKMatrix4MakeTranslation(0, 0, -5)))
        GLKMatrixStackPop(stack)
        #expect(GLKMatrixStackSize(stack) == 1)
        GLKMatrixStackLoadMatrix4(stack, GLKMatrix4MakeScale(3, 3, 3))
        #expect(GLKMatrixStackGetMatrix2(stack).m00 == 3)
        #expect(GLKMatrixStackGetTypeID() == GLKMatrixStackGetTypeID())
    }

    @Test func descriptions() {
        #expect(NSStringFromGLKVector3(GLKVector3Make(1, 2.5, -3)) == "{1.000000, 2.500000, -3.000000}")
        #expect(NSStringFromGLKVector2(GLKVector2Make(0, 1)) == "{0.000000, 1.000000}")
        #expect(NSStringFromGLKMatrix2(GLKMatrix2(m: (1, 2, 3, 4))) == "{{1.000000, 2.000000}, {3.000000, 4.000000}}")
        #expect(NSStringFromGLKQuaternion(GLKQuaternionIdentity) == "{0.000000, 0.000000, 0.000000, 1.000000}")
        #expect(NSStringFromGLKMatrix4(GLKMatrix4Identity).hasPrefix("{{1.000000, 0.000000, 0.000000, 0.000000}, "))
    }
}
