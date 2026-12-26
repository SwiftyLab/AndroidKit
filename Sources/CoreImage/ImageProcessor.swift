// Image processor kernels: app code that reads and writes pixel memory on the CPU, as one step of an image's
// recipe. When a context renders the step, each input is rendered over the region the kernel asks for into memory of
// the kernel's input format, the kernel's `process` runs, and its output memory becomes the step's pixels.
import Foundation
import CoreGraphics

/// An input of an image processor kernel: pixel memory over a region.
public protocol CIImageProcessorInput {
    /// The rectangle, in Core Image's coordinates, that the memory covers.
    var region: CGRect { get }
    var bytesPerRow: Int { get }
    var format: CIFormat { get }
    /// The first byte of the region's top row.
    var baseAddress: UnsafeRawPointer { get }
    /// A value that changes when the input's pixels or region do.
    var digest: UInt64 { get }
    var roiTileIndex: Int { get }
    var roiTileCount: Int { get }
}

/// The output of an image processor kernel: pixel memory over a region, for `process` to fill.
public protocol CIImageProcessorOutput {
    var region: CGRect { get }
    var bytesPerRow: Int { get }
    var format: CIFormat { get }
    /// The first byte of the region's top row.
    var baseAddress: UnsafeMutableRawPointer { get }
    var digest: UInt64 { get }
}

/// A step of an image whose pixels app code computes. Subclass it and override the class methods; `process` gets
/// CPU memory (there's no Metal here).
open class CIImageProcessorKernel: NSObject {
    /// Writes the output from the inputs. The default writes nothing, leaving the output clear.
    open class func process(with inputs: [any CIImageProcessorInput]?, arguments: [String: Any]?,
                            output: any CIImageProcessorOutput) throws {}

    /// Writes several outputs. The default calls the single-output `process` for the first.
    open class func process(with inputs: [any CIImageProcessorInput]?, arguments: [String: Any]?,
                            outputs: [any CIImageProcessorOutput]) throws {
        if let first = outputs.first { try process(with: inputs, arguments: arguments, output: first) }
    }

    /// The part of input `inputIndex` the kernel reads to make `outputRect`. The default is `outputRect`.
    open class func roi(forInput inputIndex: Int32, arguments: [String: Any]?, outputRect: CGRect) -> CGRect {
        outputRect
    }

    /// The parts of an input the kernel reads, as rectangles. Here they're rendered as one region covering them all.
    open class func roiTileArray(forInput inputIndex: Int32, arguments: [String: Any]?, outputRect: CGRect) -> [CIVector] {
        [CIVector(cgRect: roi(forInput: inputIndex, arguments: arguments, outputRect: outputRect))]
    }

    /// The format of input `inputIndex`'s memory; 0 (the default) is the working format, RGBA8.
    open class func formatForInput(at inputIndex: Int32) -> CIFormat { CIFormat(rawValue: 0) }

    /// The output's format; 0 (the default) is the working format, RGBA8.
    open class var outputFormat: CIFormat { CIFormat(rawValue: 0) }

    open class func outputFormat(at outputIndex: Int32, arguments: [String: Any]?) -> CIFormat { outputFormat }

    open class var outputIsOpaque: Bool { false }

    /// Kept for the API: inputs are always rendered before `process` runs.
    open class var synchronizeInputs: Bool { true }

    /// An image whose pixels over `extent` this kernel computes from the inputs.
    open class func apply(withExtent extent: CGRect, inputs: [CIImage]?, arguments: [String: Any]?) throws -> CIImage {
        let node = ProcessorNode(kernel: self, extents: [extent], inputs: (inputs ?? []).map(\.recipe), arguments: arguments)
        return CIImage(recipe: .processor(node, output: 0))
    }

    /// Images for several outputs computed together, one for each extent.
    open class func apply(withExtents extents: [CIVector], inputs: [CIImage]?, arguments: [String: Any]?) throws -> [CIImage] {
        let node = ProcessorNode(kernel: self, extents: extents.map(\.cgRectValue), inputs: (inputs ?? []).map(\.recipe),
                                 arguments: arguments)
        return extents.indices.map { CIImage(recipe: .processor(node, output: $0)) }
    }

    /// An image covering the tiles. They're computed as the one rectangle that covers them.
    open class func apply(tiledExtent tileExtents: [CIVector], inputs: [CIImage]?, arguments args: [String: Any]?) throws -> CIImage {
        let extent = tileExtents.map(\.cgRectValue).reduce(CGRect.null) { $0.union($1) }
        return try apply(withExtent: extent, inputs: inputs, arguments: args)
    }
}

/// The working format, for a kernel's 0 or a format the renderer can't lay out.
private func layout(_ format: CIFormat) -> (CIFormat, PixelLayout) {
    if let l = PixelLayout(format) { return (format, l) }
    return (.RGBA8, PixelLayout(.RGBA8)!)
}

private func digest(_ r: PixelRect, _ salt: Int) -> UInt64 {
    var h: UInt64 = 0xcbf29ce484222325
    for v in [r.x, r.y, r.width, r.height, salt] {
        h ^= UInt64(bitPattern: Int64(v))
        h = h &* 0x100000001b3
    }
    return h
}

private final class ProcessorInputBuffer: CIImageProcessorInput {
    let region: CGRect, bytesPerRow: Int, format: CIFormat, digest: UInt64
    let storage: UnsafeMutableRawBufferPointer
    var baseAddress: UnsafeRawPointer { UnsafeRawPointer(storage.baseAddress!) }
    var roiTileIndex: Int { 0 }
    var roiTileCount: Int { 1 }

    init(_ plane: Plane, format: CIFormat, layout: PixelLayout, salt: Int) {
        let r = plane.rect
        region = CGRect(x: r.x, y: r.y, width: r.width, height: r.height)
        bytesPerRow = max(1, r.width) * layout.bytesPerPixel
        self.format = format
        digest = CoreImage.digest(r, salt)
        storage = .allocate(byteCount: max(1, bytesPerRow * r.height), alignment: 16)
        storage.initializeMemory(as: UInt8.self, repeating: 0)
        plane.write(r, to: storage.baseAddress!, bytesPerRow: bytesPerRow, layout: layout, clamp: layout.scalar == .u8 || layout.scalar == .u16)
    }

    deinit { storage.deallocate() }
}

private final class ProcessorOutputBuffer: CIImageProcessorOutput {
    let rect: PixelRect, bytesPerRow: Int, format: CIFormat, layout: PixelLayout, digest: UInt64
    let storage: UnsafeMutableRawBufferPointer
    var region: CGRect { CGRect(x: rect.x, y: rect.y, width: rect.width, height: rect.height) }
    var baseAddress: UnsafeMutableRawPointer { storage.baseAddress! }

    init(_ rect: PixelRect, format: CIFormat, layout: PixelLayout, salt: Int) {
        self.rect = rect
        self.format = format
        self.layout = layout
        bytesPerRow = max(1, rect.width) * layout.bytesPerPixel
        digest = CoreImage.digest(rect, salt)
        storage = .allocate(byteCount: max(1, bytesPerRow * rect.height), alignment: 16)
        storage.initializeMemory(as: UInt8.self, repeating: 0)
    }

    var plane: Plane { Plane.read(rect, from: UnsafeRawPointer(baseAddress), bytesPerRow: bytesPerRow, layout: layout) }

    deinit { storage.deallocate() }
}

/// A processor kernel applied to inputs: what `.processor` recipes render.
final class ProcessorNode {
    let kernel: CIImageProcessorKernel.Type
    let extents: [CGRect]
    let inputs: [Recipe]
    let arguments: [String: Any]?

    init(kernel: CIImageProcessorKernel.Type, extents: [CGRect], inputs: [Recipe], arguments: [String: Any]?) {
        self.kernel = kernel
        self.extents = extents
        self.inputs = inputs
        self.arguments = arguments
    }

    /// Output `index` over `r`: clear where the kernel throws or writes nothing.
    func render(output index: Int, _ r: PixelRect) -> Plane {
        var result = Plane(rect: r)
        let region = r.clipped(to: extents[index])
        guard !region.isEmpty else { return result }
        let outputRect = CGRect(x: region.x, y: region.y, width: region.width, height: region.height)

        var inputBuffers: [ProcessorInputBuffer] = []
        for (i, input) in inputs.enumerated() {
            let tiles = kernel.roiTileArray(forInput: Int32(i), arguments: arguments, outputRect: outputRect)
            let roi = tiles.map(\.cgRectValue).reduce(CGRect.null) { $0.union($1) }
            let rect = PixelRect(covering: roi) ?? PixelRect(x: region.x, y: region.y, width: 0, height: 0)
            let (format, l) = layout(kernel.formatForInput(at: Int32(i)))
            inputBuffers.append(ProcessorInputBuffer(input.render(rect), format: format, layout: l, salt: i))
        }

        let outputs: [ProcessorOutputBuffer] = extents.indices.map { k in
            let rect = k == index ? region : r.clipped(to: extents[k])
            let (format, l) = layout(kernel.outputFormat(at: Int32(k), arguments: arguments))
            return ProcessorOutputBuffer(rect, format: format, layout: l, salt: k)
        }
        do {
            if outputs.count == 1 {
                try kernel.process(with: inputBuffers, arguments: arguments, output: outputs[0])
            } else {
                try kernel.process(with: inputBuffers, arguments: arguments, outputs: outputs)
            }
        } catch {
            return result
        }
        let plane = outputs[index].plane
        for y in region.y..<region.maxY {
            for x in region.x..<region.maxX {
                var c = plane.pixel(x, y)
                if kernel.outputIsOpaque { c.w = 1 }
                result.set(x, y, c)
            }
        }
        return result
    }
}
