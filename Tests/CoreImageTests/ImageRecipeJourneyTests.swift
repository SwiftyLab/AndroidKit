import Foundation
import Testing
import CoreGraphics
import CoreImage

@Suite struct ImageRecipeJourneyTests {
    private let extent = CGRect(x: 0, y: 0, width: 4, height: 4)
    private let space = CGColorSpaceCreateDeviceRGB()

    @Test func opaqueBlendModesCompositeEveryPixelWithTheExpectedAlpha() throws {
        let context = CIContext()
        let first = CIImage.red.cropped(to: extent)
        let second = CIImage.blue.cropped(to: extent)
        let modes: [([CIBlendKernel], [UInt8])] = [
            ([.source, .sourceIn, .sourceAtop, .hardLight], [255, 0, 0, 255]),
            ([.destination, .destinationIn, .destinationAtop, .overlay], [0, 0, 255, 255]),
            ([.clear, .exclusiveOr, .sourceOut, .destinationOut], [0, 0, 0, 0]),
            ([.componentMultiply, .componentMin, .linearBurn], [0, 0, 0, 255]),
            ([.componentMax, .linearDodge, .exclusion], [255, 0, 255, 255])
        ]
        for (kernels, pixel) in modes {
            for kernel in kernels {
                let result = try #require(kernel.apply(foreground: first, background: second, colorSpace: space))
                let image = try #require(context.createCGImage(result, from: extent))
                #expect(Array(image.bitmap.pixels.prefix(4)) == pixel)
                #expect(Array(image.bitmap.pixels.suffix(4)) == pixel)
            }
        }
        let other: [CIBlendKernel] = [.colorDodge, .colorBurn, .softLight, .hue, .saturation, .divide, .vividLight,
                                      .linearLight, .pinLight, .hardMix, .darkerColor, .lighterColor]
        for kernel in other {
            let result = try #require(kernel.apply(foreground: first, background: second, colorSpace: space))
            let image = try #require(context.createCGImage(result, from: extent))
            #expect(image.width == 4)
            #expect(image.height == 4)
            #expect(image.bitmap.pixels[3] == 255)
            #expect(Array(image.bitmap.pixels.prefix(4)) == Array(image.bitmap.pixels.suffix(4)))
        }
    }

    @Test func intermediateRecipesAndRenderTasksProduceTheSamePixels() throws {
        let context = CIContext(options: [CIContextOption("working_color_space"): space])
        #expect(context.workingColorSpace == space)
        #expect(context.workingFormat == .RGBA8)
        #expect(context.outputImageMaximumSize().width >= extent.width)
        for source in [CIImage.black, .white, .gray, .red, .green, .blue] {
            let image = source.cropped(to: extent).clamped(to: extent).cropped(to: extent)
                .samplingLinear().insertingIntermediate().insertingIntermediate(cache: true).insertingTiledIntermediate()
            let working = try #require(image.matchedToWorkingSpace(from: space))
            let output = try #require(working.matchedFromWorkingSpace(to: space))
            let rendered = try #require(context.createCGImage(output, from: extent, format: .RGBA8, colorSpace: space))
            let copy = CIImage(cgImage: rendered, options: [:]).settingProperties(["sample": "test"])
            #expect(copy.properties["sample"] as? String == "test")
            #expect(copy.colorSpace != nil)
            #expect(copy.url == nil)
            let deferred = try #require(context.createCGImage(copy, from: extent, format: .RGBA8, colorSpace: space, deferred: true))
            let hdr = try #require(context.createCGImage(copy, from: extent, format: .RGBA8, colorSpace: space,
                                                         deferred: false, calculateHDRStats: true))
            #expect(deferred.bitmap.pixels == rendered.bitmap.pixels)
            #expect(context.calculateHDRStats(for: hdr).bitmap.pixels == rendered.bitmap.pixels)
            var buffer = [UInt8](repeating: 0, count: 64)
            try buffer.withUnsafeMutableBytes { bytes in
                let destination = CIRenderDestination(bitmapData: bytes.baseAddress!, width: 4, height: 4, bytesPerRow: 16, format: .RGBA8)
                let task = try context.startTask(toRender: output, to: destination)
                let info = try task.waitUntilCompleted()
                #expect(task.plannedPixelsOverdrawn == 0)
                #expect(task.plannedPeakMemory > 0)
                #expect(info.passCount > 0)
                #expect(info.kernelExecutionTime >= 0)
                #expect(info.kernelCompileTime == 0)
            }
            #expect(buffer == rendered.bitmap.pixels)
        }
        context.clearCaches()
        context.reclaimResources()
    }

    @Test func vectorTransformsAndRegionOperationsFeedTheAccumulator() throws {
        let a = try #require(CIColor(red: 1, green: 0, blue: 0, alpha: 1, colorSpace: space))
        let b = try #require(CIColor(red: 1, green: 0, blue: 0, colorSpace: space))
        #expect(a.colorSpace.model == .rgb)
        #expect(a.isEqual(b))
        #expect(a.hash == b.hash)
        let vector = CIVector(values: [1, 2, 3], count: 3)
        #expect(vector.isEqual(CIVector(x: 1, y: 2, z: 3)))
        #expect(vector.hash == CIVector(x: 1, y: 2, z: 3).hash)
        let translation = CIVector(cgAffineTransform: CGAffineTransform(translationX: CIVector(x: 2).x, y: 0))
        let sampler = CISampler(image: CIImage(color: a).cropped(to: extent))
        let duplicate = try #require(sampler.copy(with: nil) as? CISampler)
        let region = duplicate.definition
        let shifted = region.transform(by: translation.cgAffineTransformValue, interior: false)
        let overlap = region.intersect(with: shifted)
        let union = region.union(with: shifted)
        #expect(overlap.extent.width == 2)
        #expect(union.extent.width == 6)
        let copy = try #require(region.copy(with: nil) as? CIFilterShape)
        #expect(copy.isEqual(region))
        #expect(copy.hash == region.hash)
        let accumulator = try #require(CIImageAccumulator(extent: extent, format: .RGBA8, colorSpace: space))
        accumulator.setImage(CIImage(color: b).cropped(to: extent))
        accumulator.setImage(CIImage.green.cropped(to: extent), dirtyRect: overlap.extent)
        #expect(accumulator.extent == extent)
        #expect(accumulator.format == .RGBA8)
        let result = try #require(CIContext().createCGImage(accumulator.image(), from: extent))
        #expect(Array(result.bitmap.pixels.prefix(4)) == [255, 0, 0, 255])
        #expect(Array(result.bitmap.pixels.suffix(4)) == [0, 255, 0, 255])
    }

    @Test func barcodeDescriptorsPreserveThePayloadThroughKeyedCoding() throws {
        let data = Data([1, 2, 3])
        let qr = try #require(CIQRCodeDescriptor(payload: data, symbolVersion: 2, maskPattern: 3, errorCorrectionLevel: .levelQ))
        let aztec = try #require(CIAztecCodeDescriptor(payload: data, isCompact: true, layerCount: 2, dataCodewordCount: 3))
        let pdf = try #require(CIPDF417CodeDescriptor(payload: data, isCompact: true, rowCount: 3, columnCount: 2))
        let matrix = try #require(CIDataMatrixCodeDescriptor(payload: data, rowCount: 10, columnCount: 10, eccVersion: .v200))
        #expect(CIBarcodeDescriptor.supportsSecureCoding)
        #expect(qr.errorCorrectedPayload == data)
        #expect(aztec.errorCorrectedPayload == data && aztec.isCompact && aztec.dataCodewordCount == 3)
        #expect(pdf.errorCorrectedPayload == data && pdf.isCompact && pdf.rowCount == 3)
        #expect(matrix.errorCorrectedPayload == data && matrix.columnCount == 10 && matrix.rowCount == 10)
        let descriptors: [CIBarcodeDescriptor] = [qr, aztec, pdf, matrix]
        for descriptor in descriptors {
            let coder = NSKeyedArchiver(requiringSecureCoding: false)
            descriptor.encode(with: coder)
            coder.finishEncoding()
            let decoder = try NSKeyedUnarchiver(forReadingFrom: coder.encodedData)
            decoder.requiresSecureCoding = false
            let restored = try #require(type(of: descriptor).init(coder: decoder))
            decoder.finishDecoding()
            #expect(restored.isEqual(descriptor))
            #expect(restored.hash == descriptor.hash)
            #expect(restored.isEqual(descriptor.copy(with: nil)))
        }
    }
}
