import GLKit
import Testing

private func matches(_ lhs: GLKMatrix3, _ rhs: GLKMatrix3) -> Bool {
    (0..<3).allSatisfy { index in
        GLKVector3Distance(GLKMatrix3GetColumn(lhs, Int32(index)), GLKMatrix3GetColumn(rhs, Int32(index))) < 1e-4
    }
}

private func matches(_ lhs: GLKMatrix4, _ rhs: GLKMatrix4) -> Bool {
    (0..<4).allSatisfy { index in
        GLKVector4Distance(GLKMatrix4GetColumn(lhs, Int32(index)), GLKMatrix4GetColumn(rhs, Int32(index))) < 1e-4
    }
}

@Suite struct GLKPipelineTests {
    @Test func textureAtlasCoordinatesRoundTripThroughPixelsAndClipSpace() {
        var pixels: [Float] = [64, 96]
        let point = GLKVector2MakeWithArray(&pixels)
        var size = GLKVector2()
        size.x = 256
        size.y = 128
        let uv = GLKVector2Divide(point, size)
        #expect(uv.s == 0.25 && uv.t == 0.75)
        #expect(GLKVector2AllEqualToVector2(GLKVector2Multiply(uv, size), point))
        let clip = GLKVector2SubtractScalar(GLKVector2MultiplyScalar(uv, 2), 1)
        #expect(clip.x == -0.5 && clip.y == 0.5)
        #expect(GLKVector2AllEqualToVector2(GLKVector2DivideScalar(GLKVector2AddScalar(clip, 1), 2), uv))

        var edge = GLKVector2()
        edge.s = 1
        edge.t = 1
        let outside = GLKVector2Add(uv, clip)
        let clamped = GLKVector2Maximum(GLKVector2(), GLKVector2Minimum(edge, outside))
        #expect(clamped.x == 0 && clamped.y == 1)
        #expect(GLKVector2AllGreaterThanVector2(edge, uv) && GLKVector2AllGreaterThanScalar(uv, 0))
        #expect(!GLKVector2AllGreaterThanVector2(edge, clamped))
        #expect(GLKVector2AllGreaterThanOrEqualToVector2(edge, clamped))
        #expect(GLKVector2AllGreaterThanOrEqualToScalar(clamped, 0))
        let opposite = GLKVector2Negate(clip)
        #expect(GLKVector2AllEqualToScalar(GLKVector2Lerp(clip, opposite, 0.5), 0))
        #expect(abs(GLKVector2Distance(clip, opposite) - Float(2).squareRoot()) < 1e-5)
        let axis = GLKVector2Normalize(GLKVector2Make(0, 12))
        #expect(GLKVector2DotProduct(axis, clip) == 0.5)
        #expect(GLKVector2AllEqualToVector2(GLKVector2Project(clip, axis), GLKVector2Make(0, 0.5)))
    }

    @Test func volumeTextureCoordinatesAndColorChannelsShareStorage() {
        var sample = GLKVector3()
        sample.x = 2
        sample.y = 4
        sample.z = 6
        let resolution = GLKVector3Make(8, 8, 8)
        let uvw = GLKVector3Divide(sample, resolution)
        #expect(uvw.s == 0.25 && uvw.t == 0.5 && uvw.p == 0.75)
        #expect(GLKVector3AllEqualToVector3(GLKVector3Multiply(uvw, resolution), sample))
        let shifted = GLKVector3SubtractScalar(uvw, 0.5)
        let reflected = GLKVector3AddScalar(GLKVector3Negate(shifted), 0.5)
        var color = GLKVector3()
        color.s = reflected.x
        color.t = reflected.y
        color.p = reflected.z
        #expect(color.r == 0.75 && color.g == 0.5 && color.b == 0.25)
        color.r = 1
        color.g = 1
        color.b = 1
        let limit = GLKVector3DivideScalar(color, 2)
        let clipped = GLKVector3Minimum(limit, reflected)
        #expect(GLKVector3AllGreaterThanOrEqualToVector3(limit, clipped))
        #expect(GLKVector3AllEqualToVector3(clipped, GLKVector3Make(0.5, 0.5, 0.25)))
    }

    @Test func blendingAndProjectingFourChannelSamples() {
        var channels: [Float] = [1, 0.5, 0.25, 1]
        let base = GLKVector4MakeWithArray(&channels)
        var tint = GLKVector4()
        tint.r = 0.25
        tint.g = 0.5
        tint.b = 1
        tint.a = 0.5
        #expect(tint.s == 0.25 && tint.t == 0.5 && tint.p == 1 && tint.q == 0.5)
        var origin = GLKVector4()
        origin.s = tint.x
        origin.t = tint.y
        origin.p = tint.z
        origin.q = tint.w
        #expect(GLKVector4AllEqualToVector4(origin, tint))
        origin.x = 0
        origin.y = 0
        origin.z = 0
        origin.w = 0
        let shaded = GLKVector4Multiply(base, tint)
        #expect(shaded.r == 0.25 && shaded.g == 0.25 && shaded.b == 0.25 && shaded.a == 0.5)
        #expect(GLKVector4AllEqualToVector4(GLKVector4Divide(shaded, tint), base))
        let blend = GLKVector4Lerp(base, tint, 0.5)
        #expect(GLKVector4AllEqualToVector4(blend, GLKVector4DivideScalar(GLKVector4Add(base, tint), 2)))
        #expect(GLKVector4AllEqualToVector4(GLKVector4Subtract(GLKVector4MultiplyScalar(blend, 2), base), tint))
        let ceiling = GLKVector4AddScalar(origin, 1)
        let dark = GLKVector4SubtractScalar(shaded, 0.5)
        #expect(GLKVector4AllEqualToScalar(GLKVector4Maximum(origin, dark), 0))
        let highlight = GLKVector4Minimum(ceiling, GLKVector4AddScalar(shaded, 1))
        #expect(GLKVector4AllEqualToScalar(highlight, 1))
        #expect(GLKVector4AllGreaterThanVector4(highlight, shaded) && GLKVector4AllGreaterThanScalar(shaded, 0))
        #expect(GLKVector4AllGreaterThanOrEqualToVector4(base, shaded) && GLKVector4AllGreaterThanOrEqualToScalar(shaded, 0.25))
        let direction = GLKVector4Normalize(ceiling)
        #expect(GLKVector4Length(ceiling) == 2)
        #expect(GLKVector4DotProduct(direction, direction) == 1)
        #expect(GLKVector4AllEqualToScalar(GLKVector4Project(shaded, direction), 0.3125))
        #expect(NSStringFromGLKVector4(shaded).contains("0.500000"))
    }

    @Test func tangentBasisImportsFromRowsAndColumnsAndEditsInPlace() {
        let x = GLKVector3Make(1, 2, 3), y = GLKVector3Make(4, 5, 6), z = GLKVector3Make(7, 8, 9)
        var values: [Float] = [1, 2, 3, 4, 5, 6, 7, 8, 9]
        var basis = GLKMatrix3()
        basis.m00 = x.x
        basis.m01 = x.y
        basis.m02 = x.z
        basis.m10 = y.x
        basis.m11 = y.y
        basis.m12 = y.z
        basis.m20 = z.x
        basis.m21 = z.y
        basis.m22 = z.z
        let fields = [basis.m00, basis.m01, basis.m02, basis.m10, basis.m11, basis.m12, basis.m20, basis.m21, basis.m22]
        #expect(fields == values)
        let columns = GLKMatrix3MakeWithArray(&values)
        let rows = GLKMatrix3MakeWithArrayAndTranspose(&values)
        #expect(matches(columns, basis) && matches(rows, GLKMatrix3Transpose(basis)))
        #expect(matches(columns, GLKMatrix3Make(1, 2, 3, 4, 5, 6, 7, 8, 9)))
        #expect(matches(rows, GLKMatrix3MakeAndTranspose(1, 2, 3, 4, 5, 6, 7, 8, 9)))
        #expect(matches(GLKMatrix3MakeWithRows(x, y, z), rows))
        #expect(matches(GLKMatrix3MakeWithColumns(x, y, z), columns))
        #expect(GLKVector3AllEqualToVector3(GLKMatrix3GetRow(rows, 1), y))
        let edited = GLKMatrix3SetColumn(basis, 2, x)
        let transposedEdit = GLKMatrix3SetRow(rows, 2, x)
        #expect(matches(GLKMatrix3Transpose(edited), transposedEdit))
        #expect(matches(GLKMatrix3Subtract(GLKMatrix3Add(columns, rows), rows), columns))
        #expect(NSStringFromGLKMatrix3(columns).hasPrefix("{" + NSStringFromGLKVector3(x)))

        var uv = GLKMatrix2()
        uv.m00 = basis.m00
        uv.m01 = basis.m01
        uv.m10 = basis.m10
        uv.m11 = basis.m11
        let packed = GLKMatrix2(m2: uv.m2)
        uv.m2 = (packed.m2.1, packed.m2.0)
        #expect([uv.m00, uv.m01, uv.m10, uv.m11] == [4, 5, 1, 2])
    }

    @Test func loadingARowMajorModelTransformPreservesItsTranslationColumn() {
        let right = GLKVector4Make(0, 2, 0, 0)
        let up = GLKVector4Make(-3, 0, 0, 0)
        let forward = GLKVector4Make(0, 0, 4, 0)
        let position = GLKVector4Make(5, 6, -7, 1)
        var model = GLKMatrix4()
        model.m00 = right.x
        model.m01 = right.y
        model.m02 = right.z
        model.m03 = right.w
        model.m10 = up.x
        model.m11 = up.y
        model.m12 = up.z
        model.m13 = up.w
        model.m20 = forward.x
        model.m21 = forward.y
        model.m22 = forward.z
        model.m23 = forward.w
        model.m30 = position.x
        model.m31 = position.y
        model.m32 = position.z
        model.m33 = position.w
        var values: [Float] = [
            model.m00, model.m10, model.m20, model.m30,
            model.m01, model.m11, model.m21, model.m31,
            model.m02, model.m12, model.m22, model.m32,
            model.m03, model.m13, model.m23, model.m33,
        ]
        #expect(values == [0, -3, 0, 5, 2, 0, 0, 6, 0, 0, 4, -7, 0, 0, 0, 1])
        let imported = GLKMatrix4MakeWithArrayAndTranspose(&values)
        let transposed = GLKMatrix4MakeWithArray(&values)
        #expect(matches(imported, model))
        let uv = GLKMatrix4GetMatrix2(imported)
        #expect(uv.m01 == 2 && uv.m10 == -3)
        #expect(matches(transposed, GLKMatrix4MakeWithRows(right, up, forward, position)))
        let local = GLKMatrix4Transpose(GLKMatrix4SetRow(transposed, 3, GLKVector4Make(0, 0, 0, 1)))
        let delta = GLKMatrix4Subtract(model, local)
        #expect(GLKVector4AllEqualToVector4(GLKMatrix4GetColumn(delta, 3), GLKVector4Make(5, 6, -7, 0)))
        #expect(matches(GLKMatrix4Add(local, delta), model))
    }

    @Test func jointRotationsMatchBetweenAnimationKeysMatricesAndVertexBuffers() {
        let angle = Float.pi / 2
        let axis = GLKVector3Make(0, 0, 1)
        let turn = GLKQuaternionMakeWithAngleAndVector3Axis(angle, axis)
        var opposite = GLKQuaternion()
        opposite.x = -turn.x
        opposite.y = -turn.y
        opposite.z = -turn.z
        opposite.w = -turn.w
        let halfway = GLKQuaternionSlerp(turn, opposite, 0.5)
        #expect(abs(GLKQuaternionLength(halfway) - 1) < 1e-5)
        #expect(GLKQuaternionLength(GLKQuaternionAdd(turn, opposite)) == 0)
        let doubled = GLKQuaternionSubtract(turn, opposite)
        #expect(abs(GLKQuaternionLength(doubled) - 2) < 1e-5)
        var encoded = [turn.x, turn.y, turn.z, turn.w]
        var decoded = GLKQuaternionMakeWithArray(&encoded)
        #expect(matches(GLKMatrix3MakeWithQuaternion(decoded), GLKMatrix3MakeZRotation(angle)))
        decoded.v = GLKVector3()
        decoded.s = 1
        #expect(matches(GLKMatrix3MakeWithQuaternion(decoded), GLKMatrix3Identity))

        var vertices = [GLKVector4Make(1, 0, 0, 1), GLKVector4Make(0, 1, 0, 0), GLKVector4Make(1, 1, 1, 1)]
        let untouched = vertices[2]
        GLKQuaternionRotateVector4Array(halfway, &vertices, 2)
        #expect(GLKVector4Distance(vertices[0], GLKVector4Make(0, 1, 0, 1)) < 1e-5)
        #expect(GLKVector4Distance(vertices[1], GLKVector4Make(-1, 0, 0, 0)) < 1e-5)
        #expect(GLKVector4AllEqualToVector4(vertices[2], untouched))
        let inverse = GLKMatrix4MakeWithQuaternion(GLKQuaternionConjugate(halfway))
        GLKMatrix4MultiplyVector4Array(inverse, &vertices, 2)
        #expect(GLKVector4Distance(vertices[0], GLKVector4Make(1, 0, 0, 1)) < 1e-5)
        #expect(GLKVector4Distance(vertices[1], GLKVector4Make(0, 1, 0, 0)) < 1e-5)
    }

    @Test func halfTurnsAroundPrincipalAxesSurviveMatrixQuaternionRoundTrips() {
        let rotations = [
            GLKMatrix3MakeXRotation(.pi), GLKMatrix3MakeYRotation(.pi), GLKMatrix3MakeZRotation(.pi),
        ]
        let point = GLKVector4Make(2, -3, 5, 1)
        for rotation in rotations {
            let key = GLKQuaternionMakeWithMatrix3(rotation)
            #expect(abs(GLKQuaternionLength(key) - 1) < 1e-5)
            #expect(matches(GLKMatrix3MakeWithQuaternion(key), rotation))
            let reconstructed = GLKQuaternionMakeWithVector3(key.v, key.s)
            let rotated = GLKQuaternionRotateVector4(reconstructed, point)
            let expected = GLKMatrix4MultiplyVector4(GLKMatrix4MakeWithQuaternion(key), point)
            #expect(GLKVector4Distance(rotated, expected) < 1e-5)
            #expect(GLKVector4Distance(GLKQuaternionRotateVector4(key, rotated), point) < 1e-4)
        }
    }

    @Test func cameraAxisOrderAndLocalOffsetsAgreeForThreeAndFourComponentInputs() {
        let pitch: Float = 0.8, yaw: Float = -0.6
        let x = GLKVector3Make(1, 0, 0), y = GLKVector3Make(0, 1, 0)
        let rotation = GLKMatrix4Multiply(GLKMatrix4MakeYRotation(yaw), GLKMatrix4MakeXRotation(pitch))
        let euler = GLKMatrix4RotateX(GLKMatrix4RotateY(GLKMatrix4Identity, yaw), pitch)
        let turned = GLKMatrix4RotateWithVector3(GLKMatrix4Identity, yaw, y)
        let axes = GLKMatrix4RotateWithVector4(turned, pitch, GLKVector4MakeWithVector3(x, 0))
        #expect(matches(rotation, euler) && matches(rotation, axes))
        let basis = GLKMatrix3Rotate(GLKMatrix3MakeRotation(yaw, 0, 1, 0), pitch, 1, 0, 0)
        #expect(matches(basis, GLKMatrix4GetMatrix3(rotation)))

        let offset = GLKVector3Make(1, -2, 3)
        let scale = GLKVector3Make(2, 3, 4)
        let shifted = GLKMatrix4Translate(rotation, 1, -2, 3)
        let shift3 = GLKMatrix4TranslateWithVector3(rotation, offset)
        let shift4 = GLKMatrix4TranslateWithVector4(rotation, GLKVector4MakeWithVector3(offset, 1))
        #expect(matches(shifted, shift3) && matches(shifted, shift4))
        let model = GLKMatrix4ScaleWithVector3(shift3, scale)
        #expect(matches(model, GLKMatrix4ScaleWithVector4(shift4, GLKVector4MakeWithVector3(scale, 1))))
        let origin = GLKMatrix4MultiplyVector3WithTranslation(model, GLKVector3())
        let displacement = GLKVector3Subtract(origin, GLKMatrix3MultiplyVector3(basis, offset))
        #expect(GLKVector3Length(displacement) < 1e-5)
    }

    @Test func nonuniformScalingNeedsAnInverseTransposeForSurfaceNormals() {
        let angle = Float.pi / 3
        let scale = GLKVector3Make(2, 3, 4)
        let y = GLKVector3Make(0, 1, 0)
        let z = GLKVector4Make(0, 0, 1, 0)
        let rotated = GLKMatrix3RotateZ(GLKMatrix3RotateY(GLKMatrix3Identity, angle), -angle)
        let aboutY = GLKMatrix3RotateWithVector3(GLKMatrix3Identity, angle, y)
        let aboutZ = GLKMatrix3RotateWithVector4(aboutY, -angle, z)
        #expect(matches(aboutY, GLKMatrix3MakeYRotation(angle)))
        #expect(matches(rotated, aboutZ))
        let model = GLKMatrix3ScaleWithVector3(rotated, scale)
        #expect(matches(model, GLKMatrix3ScaleWithVector4(aboutZ, GLKVector4MakeWithVector3(scale, 1))))
        #expect(matches(model, GLKMatrix3Scale(rotated, 2, 3, 4)))
        var valid = false
        let inverse = GLKMatrix3Invert(model, &valid)
        #expect(valid && matches(GLKMatrix3Multiply(inverse, model), GLKMatrix3Identity))
        let normal = GLKMatrix3InvertAndTranspose(model, &valid)
        #expect(valid && matches(normal, GLKMatrix3Transpose(inverse)))
        var tangent = [GLKVector3Make(1, 1, 0), GLKVector3Make(0, 0, 1)]
        GLKMatrix3MultiplyVector3Array(model, &tangent, 2)
        let surface = GLKMatrix3MultiplyVector3(normal, GLKVector3Make(1, -1, 0))
        #expect(abs(GLKVector3DotProduct(surface, tangent[0])) < 1e-5)
        #expect(abs(GLKVector3DotProduct(surface, tangent[1])) < 1e-5)
        let collapsed = GLKMatrix3Invert(GLKMatrix3MakeScale(1, 0, 1), &valid)
        #expect(!valid && matches(collapsed, GLKMatrix3Identity))
    }

    @Test func hierarchyCombinesLocalAxesAndRestoresParentAfterDrawing() throws {
        let parent = try #require(GLKMatrixStackCreate(nil)?.takeRetainedValue())
        let child = try #require(GLKMatrixStackCreate(nil)?.takeRetainedValue())
        let offset = GLKVector3Make(1, 2, -8)
        let scale = GLKVector3Make(2, 1, 3)
        GLKMatrixStackTranslateWithVector3(parent, offset)
        GLKMatrixStackPush(parent)
        GLKMatrixStackRotateX(parent, 0.4)
        GLKMatrixStackRotateY(parent, -0.3)
        GLKMatrixStackRotateZ(parent, 0.2)
        GLKMatrixStackScaleWithVector3(parent, scale)
        GLKMatrixStackTranslateWithVector4(child, GLKVector4MakeWithVector3(offset, 1))
        GLKMatrixStackRotateWithVector3(child, 0.4, GLKVector3Make(1, 0, 0))
        GLKMatrixStackRotateWithVector4(child, -0.3, GLKVector4Make(0, 1, 0, 0))
        GLKMatrixStackRotate(child, 0.2, 0, 0, 1)
        GLKMatrixStackScaleWithVector4(child, GLKVector4MakeWithVector3(scale, 1))
        let model = GLKMatrixStackGetMatrix4(child)
        #expect(matches(GLKMatrixStackGetMatrix4(parent), model))
        let inverse = GLKMatrixStackGetMatrix4Inverse(child)
        #expect(matches(GLKMatrixStackGetMatrix4InverseTranspose(child), GLKMatrix4Transpose(inverse)))
        let linear = GLKMatrixStackGetMatrix3(child)
        #expect(matches(GLKMatrix3Multiply(linear, GLKMatrixStackGetMatrix3Inverse(child)), GLKMatrix3Identity))
        GLKMatrixStackPop(parent)
        let camera = GLKMatrix4MakeTranslation(1, 2, -8)
        #expect(matches(GLKMatrixStackGetMatrix4(parent), camera))
        GLKMatrixStackMultiplyMatrixStack(parent, child)
        #expect(matches(GLKMatrixStackGetMatrix4(parent), GLKMatrix4Multiply(camera, model)))
        GLKMatrixStackMultiplyMatrix4(parent, inverse)
        #expect(matches(GLKMatrixStackGetMatrix4(parent), camera))
        #expect(matches(GLKMatrixStackGetMatrix4(child), model))
    }

    @Test func perspectiveProjectionDividesEachVertexByItsOwnDepth() {
        let model = GLKMatrix4MakeTranslation(0, 0, -2)
        let projection = GLKMatrix4MakePerspective(Float.pi / 2, 1, 1, 10)
        let transform = GLKMatrix4Multiply(projection, model)
        var positions = [GLKVector3Make(1, -1, 0), GLKVector3Make(1, -1, -2)]
        var directions = positions
        GLKMatrix4MultiplyVector3Array(model, &directions, 2)
        #expect(GLKVector3AllEqualToVector3(directions[0], positions[0]))
        #expect(GLKVector3AllEqualToVector3(directions[1], positions[1]))
        GLKMatrix4MultiplyAndProjectVector3Array(transform, &positions, 2)
        #expect(abs(positions[0].x - 0.5) < 1e-5 && abs(positions[0].y + 0.5) < 1e-5)
        #expect(abs(positions[1].x - 0.25) < 1e-5 && abs(positions[1].y + 0.25) < 1e-5)
        #expect(positions[0].z < positions[1].z && positions[1].z < 1)
        var valid = true
        let degenerate = GLKMatrix4InvertAndTranspose(GLKMatrix4MakeScale(0, 1, 1), &valid)
        #expect(!valid && matches(degenerate, GLKMatrix4Identity))
        var viewport: [Int32] = [10, 20, 800, 600]
        let window = GLKMathProject(directions[0], model, projection, &viewport)
        #expect(abs(window.x - 610) < 1e-3 && abs(window.y - 170) < 1e-3)
        let restored = GLKMathUnproject(window, model, projection, &viewport, &valid)
        #expect(valid && GLKVector3Distance(restored, directions[0]) < 1e-5)
        let failed = GLKMathUnproject(window, GLKMatrix4MakeScale(0, 1, 1), projection, &viewport, &valid)
        #expect(!valid && GLKVector3AllEqualToScalar(failed, 0))
    }
}
