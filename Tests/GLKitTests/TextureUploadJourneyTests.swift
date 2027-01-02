import Dispatch
import Testing
import UIKitPlatform
@testable import GLKit

@MainActor @Suite(.serialized, .sharedState) struct TextureUploadJourneyTests {
    private typealias Failure = GLKTextureLoaderError
    private typealias Callback = @Sendable (GLKTextureInfo?, (any Error)?) -> Void

    @Test func errorIdentityIsIndependentOfSourceMetadata() {
        let codes = [
            Failure.fileOrURLNotFound, Failure.invalidNSData, Failure.invalidCGImage, Failure.unknownPathType,
            Failure.unknownFileType, Failure.pvrAtlasUnsupported, Failure.cubeMapInvalidNumFiles,
            Failure.compressedTextureUpload, Failure.uncompressedTextureUpload, Failure.unsupportedCubeMapDimensions,
            Failure.unsupportedBitDepth, Failure.unsupportedPVRFormat, Failure.dataPreprocessingFailure,
            Failure.mipmapUnsupported, Failure.unsupportedOrientation, Failure.reorientationFailure,
            Failure.alphaPremultiplicationFailure, Failure.invalidEAGLContext, Failure.incompatibleFormatSRGB,
            Failure.unsupportedTextureTarget
        ]
        var failures = Set<Failure>()
        for (index, code) in codes.enumerated() {
            let failure = Failure(code, userInfo: ["source": "sky"])
            let bridged = failure as NSError
            #expect(bridged.domain == GLKTextureLoaderErrorDomain && bridged.code == index)
            #expect(bridged.userInfo["source"] as? String == "sky")
            #expect(failure.userInfo["source"] as? String == "sky")
            #expect(failure == Failure(code))
            failures.insert(failure)
            failures.insert(Failure(code, userInfo: ["source": "floor"]))
        }
        #expect(failures.count == 20)
    }

    @Test func fileAndDataSourcesUploadMatchingTexturesAndCubeMaps() throws {
        let previous = Platforms.current
        let platform = HeadlessPlatform()
        // A tiny test image format stores the width and height followed by one repeated RGBA color.
        platform.imageDecoder = { bytes in
            guard bytes.count == 6 else { return nil }
            let width = Int(bytes[0]), height = Int(bytes[1])
            let pixels = Array(repeating: Array(bytes.suffix(4)), count: width * height).flatMap { $0 }
            return .init(width: width, height: height, pixels: pixels)
        }
        Platforms.current = platform
        defer { Platforms.current = previous }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let face = folder.appendingPathComponent("face.raw")
        let stack = folder.appendingPathComponent("stack.raw")
        let broken = folder.appendingPathComponent("broken.raw")
        let data = Data([4, 4, 32, 64, 16, 128])
        try data.write(to: face)
        try Data([4, 24, 80, 40, 20, 255]).write(to: stack)
        try Data([0]).write(to: broken)
        let context = try #require(EAGLContext(api: .openGLES3))
        let saved = EAGLContext.current()
        defer { EAGLContext.setCurrent(saved) }
        try #require(EAGLContext.setCurrent(context))
        #expect(throws: Failure(.unknownFileType)) { try GLKTextureLoader.texture(withContentsOf: broken) }
        #expect(throws: Failure(.unsupportedCubeMapDimensions)) { try GLKTextureLoader.cubeMap(withContentsOf: face) }
        #expect(throws: Failure(.unknownPathType)) {
            try GLKTextureLoader.cubeMap(withContentsOfFiles: [0, 1, 2, 3, 4, 5])
        }
        let options = [GLKTextureLoaderGenerateMipmaps: NSNumber(value: true),
                       GLKTextureLoaderOriginBottomLeft: NSNumber(value: true),
                       GLKTextureLoaderApplyPremultiplication: NSNumber(value: true)]
        let inputs: [() throws -> GLKTextureInfo] = [
            { try GLKTextureLoader.texture(withContentsOfFile: face.path, options: options) },
            { try GLKTextureLoader.texture(withContentsOf: face, options: options) },
            { try GLKTextureLoader.texture(withContentsOf: data, options: options) },
            { try GLKTextureLoader.cubeMap(withContentsOfFile: stack.path, options: options) },
            { try GLKTextureLoader.cubeMap(withContentsOf: stack, options: options) },
            { try GLKTextureLoader.cubeMap(withContentsOfFiles: [face, face.path, face, face.path, face, face.path], options: options) }
        ]
        for (index, load) in inputs.enumerated() {
            #if os(Android)
            let info = try load()
            let copy = try #require(info.copy(with: nil) as? GLKTextureInfo)
            #expect(copy.name == info.name && copy.name != 0)
            let target: GLKTextureTarget = index < 3 ? .target2D : .targetCubeMap
            #expect(info.target == target.rawValue)
            #expect(info.width == 4 && info.height == 4 && info.depth == 0 && info.arrayLength == 0)
            #expect(info.containsMipmaps && info.mimapLevelCount == 3)
            #expect(info.textureOrigin == .bottomLeft)
            #expect(info.alphaState == ((index == 3 || index == 4) ? .none : .premultiplied))
            if index == 5 {
                let reflection = GLKReflectionMapEffect()
                reflection.textureCubeMap.name = info.name
                reflection.prepareToDraw()
                let sky = GLKSkyboxEffect()
                sky.textureCubeMap.name = info.name
                sky.prepareToDraw()
                sky.draw()
                #expect(sky.textureCubeMap.name == reflection.textureCubeMap.name)
            }
            #else
            #expect(throws: Failure(.invalidEAGLContext)) { try load() }
            #endif
        }
    }

    private func expectCallback(_ code: Failure.Code, _ start: (@escaping Callback) -> Void) async {
        let received: Failure.Code? = await withCheckedContinuation { done in
            start { info, error in
                done.resume(returning: info == nil ? (error as? Failure)?.code : nil)
            }
        }
        #expect(received == code)
    }

    private func expectFailure(_ code: Failure.Code, _ operation: () async throws -> GLKTextureInfo) async throws {
        do {
            _ = try await operation()
            Issue.record("Unexpectedly loaded a malformed texture")
        } catch let failure as Failure {
            #expect(failure.code == code)
        }
    }

    @Test func sharegroupLoaderReportsEquivalentErrorsThenRecovers() async throws {
        let previous = Platforms.current
        Platforms.current = HeadlessPlatform()
        defer { Platforms.current = previous }
        let context = try #require(EAGLContext(api: .openGLES3))
        let loader = GLKTextureLoader(sharegroup: context.sharegroup)
        let queue = DispatchQueue(label: "GLKitTests.texture.results")
        let name = UUID().uuidString + ".png"
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        let data = Data([0, 1])
        await expectCallback(.fileOrURLNotFound) { loader.texture(withContentsOfFile: missing.path, queue: queue, completionHandler: $0) }
        await expectCallback(.fileOrURLNotFound) { loader.texture(withContentsOf: missing, queue: nil, completionHandler: $0) }
        await expectCallback(.fileOrURLNotFound) {
            loader.texture(withName: name, scaleFactor: 1, bundle: nil, queue: queue, completionHandler: $0)
        }
        await expectCallback(.invalidNSData) { loader.texture(withContentsOf: data, queue: queue, completionHandler: $0) }
        await expectCallback(.cubeMapInvalidNumFiles) {
            loader.cubeMap(withContentsOfFiles: [missing], queue: queue, completionHandler: $0)
        }
        await expectCallback(.fileOrURLNotFound) { loader.cubeMap(withContentsOfFile: missing.path, queue: nil, completionHandler: $0) }
        await expectCallback(.fileOrURLNotFound) { loader.cubeMap(withContentsOf: missing, queue: queue, completionHandler: $0) }

        try await expectFailure(.fileOrURLNotFound) { try await loader.texture(withContentsOfFile: missing.path, queue: queue) }
        try await expectFailure(.fileOrURLNotFound) { try await loader.texture(withContentsOf: missing, queue: nil) }
        try await expectFailure(.fileOrURLNotFound) {
            try await loader.texture(withName: name, scaleFactor: 1, bundle: nil, queue: queue)
        }
        try await expectFailure(.invalidNSData) { try await loader.texture(withContentsOf: data, queue: queue) }
        try await expectFailure(.cubeMapInvalidNumFiles) { try await loader.cubeMap(withContentsOfFiles: [], queue: queue) }
        try await expectFailure(.fileOrURLNotFound) { try await loader.cubeMap(withContentsOfFile: missing.path, queue: nil) }
        try await expectFailure(.fileOrURLNotFound) { try await loader.cubeMap(withContentsOf: missing, queue: queue) }

        let extent = CGRect(x: 0, y: 0, width: 4, height: 2)
        let source = CIImage(color: .red).cropped(to: extent)
        let image = try #require(CIContext(eaglContext: context).createCGImage(source, from: extent))
        let second = try #require(CIContext(eaglContext: context, options: [:]).createCGImage(source, from: extent))
        #expect(image.width == second.width && image.height == second.height)
        #if os(Android)
        let callbackSize: [GLuint] = await withCheckedContinuation { done in
            loader.texture(with: image, queue: queue) { info, error in
                guard let info, error == nil else { done.resume(returning: []); return }
                done.resume(returning: [info.width, info.height])
            }
        }
        let result = try await loader.texture(with: second, queue: queue)
        #expect(callbackSize == [4, 2] && callbackSize == [result.width, result.height])
        #expect(result.textureOrigin == .topLeft && !result.containsMipmaps)
        #else
        await expectCallback(.invalidEAGLContext) { loader.texture(with: image, queue: queue, completionHandler: $0) }
        try await expectFailure(.invalidEAGLContext) { try await loader.texture(with: second, queue: queue) }
        #endif
    }
}
