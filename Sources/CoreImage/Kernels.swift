// Kernels. Custom ones are GPU programs (Metal, or the old Core Image kernel language) that Android has no compiler
// for, so the only kernels here are the built-in blend kernels, computed on the CPU. For pixel code of your own, use
// CIImageProcessorKernel.
import Foundation
import CoreGraphics

/// Maps a destination rectangle to the rectangle of input `index` a kernel reads for it.
public typealias CIKernelROICallback = (Int32, CGRect) -> CGRect


/// A step that computes an image's pixels. The instances here are the built-in blend kernels.
open class CIKernel: NSObject, @unchecked Sendable {
    let mode: BlendMode?
    private var roiSelector: Selector?

    init(mode: BlendMode?) {
        self.mode = mode
        super.init()
    }

    /// The kernel's name.
    open var name: String { mode.map { "CIBlendKernel." + $0.rawValue } ?? "" }

    /// Kept for the API: kernels here read the pixels they need without a region-of-interest method.
    open func setROISelector(_ method: Selector) { roiSelector = method }

    /// The kernel applied to the arguments over `extent`: for a blend kernel, the first two arguments are the
    /// foreground and background images. Nil when the arguments don't fit the kernel.
    open func apply(extent: CGRect, roiCallback callback: @escaping CIKernelROICallback, arguments args: [Any]) -> CIImage? {
        guard let mode, args.count >= 2, let fg = args[0] as? CIImage, let bg = args[1] as? CIImage else { return nil }
        return CIImage(recipe: .blend(fg.recipe, bg.recipe, mode)).cropped(to: extent)
    }

    @available(Android, unavailable, message: "Not available on Android: Core Image kernels are GPU programs with no compiler on Android; use CIImageProcessorKernel")
    open class func makeKernels(source string: String) -> [CIKernel]? { unavailable("makeKernels(source:)") }

    @available(Android, unavailable, message: "Not available on Android: Metal shading language kernels can't run on Android; use CIImageProcessorKernel")
    open class func kernels(withMetalString source: String) throws -> [CIKernel] { unavailable("kernels(withMetalString:)") }

    @available(Android, unavailable, message: "Not available on Android: Metal shading language kernels can't run on Android; use CIImageProcessorKernel")
    open class func kernelNames(fromMetalLibraryData data: Data) -> [String] { unavailable("kernelNames(fromMetalLibraryData:)") }

    @available(Android, unavailable, message: "Not available on Android: Core Image kernels are GPU programs with no compiler on Android; use CIImageProcessorKernel")
    public convenience init?(source string: String) { Self.unavailable("init(source:)") }

    @available(Android, unavailable, message: "Not available on Android: Metal shading language kernels can't run on Android; use CIImageProcessorKernel")
    public convenience init(functionName name: String, fromMetalLibraryData data: Data) throws {
        Self.unavailable("init(functionName:fromMetalLibraryData:)")
    }

    @available(Android, unavailable, message: "Not available on Android: Metal shading language kernels can't run on Android; use CIImageProcessorKernel")
    public convenience init(functionName name: String, fromMetalLibraryData data: Data, outputPixelFormat format: CIFormat) throws {
        Self.unavailable("init(functionName:fromMetalLibraryData:outputPixelFormat:)")
    }

    /// What API marked unavailable on Android does on Linux hosts, which ignore the attribute: it stops, as the
    /// generated unavailable API does.
    static func unavailable(_ name: String, file: StaticString = #fileID, line: UInt = #line) -> Never {
        fatalError("CoreImage: \(self).\(name) is not available on Android", file: file, line: line)
    }
}

/// A kernel that computes each pixel from the same pixel of its inputs.
open class CIColorKernel: CIKernel, @unchecked Sendable {
    @available(Android, unavailable, message: "Not available on Android: Core Image kernels are GPU programs with no compiler on Android; use CIImageProcessorKernel")
    public convenience init?(source string: String) { Self.unavailable("init(source:)") }

    /// The kernel applied to the arguments over `extent`.
    open func apply(extent: CGRect, arguments args: [Any]) -> CIImage? {
        apply(extent: extent, roiCallback: { _, r in r }, arguments: args)
    }
}

/// A kernel that moves pixels. Custom kernels can't be made here (see `CIKernel`), so there are no instances.
open class CIWarpKernel: CIKernel, @unchecked Sendable {
    @available(Android, unavailable, message: "Not available on Android: Core Image kernels are GPU programs with no compiler on Android; use CIImageProcessorKernel")
    public convenience init?(source string: String) { Self.unavailable("init(source:)") }

    open func apply(extent: CGRect, roiCallback callback: @escaping CIKernelROICallback, image: CIImage, arguments args: [Any]) -> CIImage? {
        nil
    }
}

/// A kernel that blends a foreground image over a background one.
open class CIBlendKernel: CIColorKernel, @unchecked Sendable {
    @available(Android, unavailable, message: "Not available on Android: Core Image kernels are GPU programs with no compiler on Android; use CIImageProcessorKernel")
    public convenience init?(source string: String) { Self.unavailable("init(source:)") }

    /// The foreground blended with the background; the result covers both extents.
    open func apply(foreground: CIImage, background: CIImage) -> CIImage? {
        guard let mode else { return nil }
        return CIImage(recipe: .blend(foreground.recipe, background.recipe, mode))
    }

    /// The same as `apply(foreground:background:)`: blending is always in the working space here.
    open func apply(foreground: CIImage, background: CIImage, colorSpace: CGColorSpace) -> CIImage? {
        apply(foreground: foreground, background: background)
    }

    private static let kernels: [BlendMode: CIBlendKernel] = Dictionary(uniqueKeysWithValues: BlendMode.allCases.map { ($0, CIBlendKernel(mode: $0)) })
    private static func kernel(_ mode: BlendMode) -> CIBlendKernel { kernels[mode]! }

    open class var componentAdd: CIBlendKernel { kernel(.componentAdd) }
    open class var componentMultiply: CIBlendKernel { kernel(.componentMultiply) }
    open class var componentMin: CIBlendKernel { kernel(.componentMin) }
    open class var componentMax: CIBlendKernel { kernel(.componentMax) }
    open class var clear: CIBlendKernel { kernel(.clear) }
    open class var source: CIBlendKernel { kernel(.source) }
    open class var destination: CIBlendKernel { kernel(.destination) }
    open class var sourceOver: CIBlendKernel { kernel(.sourceOver) }
    open class var destinationOver: CIBlendKernel { kernel(.destinationOver) }
    open class var sourceIn: CIBlendKernel { kernel(.sourceIn) }
    open class var destinationIn: CIBlendKernel { kernel(.destinationIn) }
    open class var sourceOut: CIBlendKernel { kernel(.sourceOut) }
    open class var destinationOut: CIBlendKernel { kernel(.destinationOut) }
    open class var sourceAtop: CIBlendKernel { kernel(.sourceAtop) }
    open class var destinationAtop: CIBlendKernel { kernel(.destinationAtop) }
    open class var exclusiveOr: CIBlendKernel { kernel(.exclusiveOr) }
    open class var multiply: CIBlendKernel { kernel(.multiply) }
    open class var screen: CIBlendKernel { kernel(.screen) }
    open class var overlay: CIBlendKernel { kernel(.overlay) }
    open class var darken: CIBlendKernel { kernel(.darken) }
    open class var lighten: CIBlendKernel { kernel(.lighten) }
    open class var colorDodge: CIBlendKernel { kernel(.colorDodge) }
    open class var colorBurn: CIBlendKernel { kernel(.colorBurn) }
    open class var hardLight: CIBlendKernel { kernel(.hardLight) }
    open class var softLight: CIBlendKernel { kernel(.softLight) }
    open class var difference: CIBlendKernel { kernel(.difference) }
    open class var exclusion: CIBlendKernel { kernel(.exclusion) }
    open class var hue: CIBlendKernel { kernel(.hue) }
    open class var saturation: CIBlendKernel { kernel(.saturation) }
    open class var color: CIBlendKernel { kernel(.color) }
    open class var luminosity: CIBlendKernel { kernel(.luminosity) }
    open class var subtract: CIBlendKernel { kernel(.subtract) }
    open class var divide: CIBlendKernel { kernel(.divide) }
    open class var linearBurn: CIBlendKernel { kernel(.linearBurn) }
    open class var linearDodge: CIBlendKernel { kernel(.linearDodge) }
    open class var vividLight: CIBlendKernel { kernel(.vividLight) }
    open class var linearLight: CIBlendKernel { kernel(.linearLight) }
    open class var pinLight: CIBlendKernel { kernel(.pinLight) }
    open class var hardMix: CIBlendKernel { kernel(.hardMix) }
    open class var darkerColor: CIBlendKernel { kernel(.darkerColor) }
    open class var lighterColor: CIBlendKernel { kernel(.lighterColor) }
}
