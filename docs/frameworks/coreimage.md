[AndroidKit](../../README.md) / [Other frameworks](README.md)

# Core Image

`CIImage` recipes, `CIFilter` by name and `CIContext`, rendered on the CPU.

<details>
<summary>More about Core Image</summary>

`CIImage`, `CIContext`, `CIFilter`, `CIColor` and `CIVector`, rendered on the CPU. A `CIImage` is a recipe (a
bitmap, a solid color, crops, affine transforms, blurs, color adjustments, compositing, blend kernels, processor
kernels), and `CIContext` runs it for the pixels asked for, in floating point, into a `CGImage` (`createCGImage`),
memory (`render(_:toBitmap:...)`, or a `CIRenderDestination` with `startTask(toRender:...)`), a Core Graphics
context (`CIContext(cgContext:)` and `draw(_:in:from:)`; `CIContext(eaglContext:)` is there for GL code, renders
on the CPU too, and its `CGImage`s go into GL textures with `GLKTextureLoader`) or a file (`jpegRepresentation`, `pngRepresentation`,
`tiffRepresentation` and the `write...` methods). The origin is the bottom left, and extents can be infinite
(`CIImage(color:)`, `clampedToExtent()`), as on iOS. `transformed(by:highQualityDownsample:)` averages the source
area when shrinking; `applyingGaussianBlur` uses an exact kernel for small radii and three box passes for large
ones. UIKit's `UIImage(ciImage:)`, `CIImage(image:)`, `CIColor(color:)` and `UIColor(ciColor:)` work.

- **Filters by name:** `CIGaussianBlur`, `CIColorControls`, `CIExposureAdjust`, `CIColorInvert`,
  `CIPhotoEffectMono`, `CIColorMatrix`, `CISourceOverCompositing`, `CIAffineTransform`, `CILanczosScaleTransform`,
  `CICrop`, `CIConstantColorGenerator` and `CIQRCodeGenerator` (byte mode, levels L, M, Q and H, one pixel a module
  with a one-module border); the color effects `CISepiaTone`, `CIColorMonochrome`, `CIFalseColor`, `CIHueAdjust`,
  `CIGammaAdjust`, `CIVibrance`, `CIColorClamp`, `CIColorPolynomial`, `CIColorPosterize`, `CIColorThreshold`,
  `CIColorThresholdOtsu`, `CIMaskToAlpha`, `CIMaximumComponent`, `CIMinimumComponent`, `CILinearToSRGBToneCurve`,
  `CISRGBToneCurveToLinear`, `CIWhitePointAdjust`, `CIToneCurve`, `CIColorCube`, `CIColorCubeWithColorSpace` and the
  seven `CIPhotoEffect...` looks; the generators `CILinearGradient`, `CISmoothLinearGradient`, `CIRadialGradient`,
  `CICheckerboardGenerator`, `CIStripesGenerator` and `CIRandomGenerator`; `CIBoxBlur`, `CIDiscBlur`,
  `CIMorphologyMaximum`, `CIMorphologyMinimum`, `CIMedianFilter`, `CIPixellate`, `CIUnsharpMask`, `CISharpenLuminance`,
  `CIConvolution3X3`, `5X5` and `7X7`, `CIVignette` and `CIVignetteEffect`; and the compositing filters
  (`CIAdditionCompositing`, `CIMultiplyCompositing`, `CIMinimumCompositing`, `CIMaximumCompositing`,
  `CISourceAtopCompositing`, `CISourceInCompositing`, `CISourceOutCompositing`, the 25 `CI...BlendMode` filters over
  the blend kernels, `CIBlendWithMask`, `CIBlendWithAlphaMask`, `CIBlendWithRedMask`, `CIBlendWithBlueMask`,
  `CIDissolveTransition` and `CIColorAbsoluteDifference`). `CIFilter.registerName(_:constructor:classAttributes:)` adds your own, a `CIFilter`
  subclass made with `init()` works, and `localizedName(forFilterName:)`, `localizedName(forCategory:)` and
  `localizedDescription(forFilterName:)` describe them.
- **Kernels:** the 40 built-in `CIBlendKernel`s (Porter-Duff, component and the W3C blend modes, including hue,
  saturation, color and luminosity), through `apply(foreground:background:)` or `CIColorKernel`'s
  `apply(extent:arguments:)`. `CIImageProcessorKernel` subclasses run on the CPU: each input is rendered over its
  `roi(forInput:...)` into memory of `formatForInput(at:)`, `process(with:arguments:output:)` fills the output's
  memory, and several outputs (`apply(withExtents:...)`) work. The first row of their memory is the region's top.
- **Image operations:** `premultiplyingAlpha()`, `unpremultiplyingAlpha()`, `convertingWorkingSpaceToLab()` and
  back (CIE L*a*b*, D65), `isOpaque`, `oriented(_:)` and `orientationTransform(for:)` with Image I/O's
  `CGImagePropertyOrientation` (declared in CoreGraphics here) or the EXIF number, `contentHeadroom` and
  `settingContentHeadroom(_:)`, `CIContext.calculateHDRStats(for:)`, and `autoAdjustmentFilters()`, which measures
  the image and returns a `CIColorControls` that stretches its contrast when it needs it.
  `applyingGainMap(_:headroom:)` multiplies each color by 2^(gain × log2 headroom), the gain map stretched over the
  image (`applyingGainMap(_:)` takes the gain map's `contentHeadroom`, else 4).
- **RAW files:** `CIRAWFilter(imageData:identifierHint:)` and `CIRAWFilter(imageURL:)` decode the file with the
  platform's decoder (Android's reads DNG on most devices) and apply `exposure`, `boostAmount`, `contrastAmount`,
  `sharpnessAmount`, `scaleFactor` and `linearSpaceFilter` to the result, turned by `orientation` first.
- **OpenGL ES textures:** `CIImage(texture:size:flipped:colorSpace:)` reads a 2D RGBA texture of the current EGL
  context when it's made (through a framebuffer and `glReadPixels`), and `CIRenderDestination(glTexture:target:width:height:)`
  renders into memory and uploads it to the texture after each render (`glTexSubImage2D`, rows turned to GL's
  bottom-up order), in the context current then.
- **Values:** `CIFilterShape`, `CISampler` (its wrap, filter and matrix options), `CIImageAccumulator`,
  `CIRenderDestination`, `CIRenderTask` and `CIRenderInfo`, `CIVector(string:)`, the barcode descriptors
  (`CIQRCodeDescriptor`, `CIAztecCodeDescriptor`, `CIPDF417CodeDescriptor`, `CIDataMatrixCodeDescriptor`, with secure
  coding), the feature types, and the option and constant names (`kCIInput...Key`, `kCIAttribute...`,
  `CIRAWFilterOption`, `CIDetector...`).
- **Detectors:** `CIDetector(ofType:context:options:)` for `CIDetectorTypeQRCode` and `CIDetectorTypeFace`, with
  `features(in:)` and `features(in:options:)`. QR codes are read in Swift
  ([QRLocator.swift](../../Sources/CoreImage/QRLocator.swift), [QRDecoder.swift](../../Sources/CoreImage/QRDecoder.swift)):
  the image is thresholded block by block (or as a whole when that finds nothing), the three finder patterns are
  found by their 1:1:3:1:1 runs, the alignment pattern refines the perspective, and the modules are read, with
  Reed-Solomon error correction, version information for versions 7 and up, and numeric, alphanumeric, byte, kanji
  and ECI segments. Several codes in one image are each found. A `CIQRCodeFeature` has the code's four corners and
  bounds in the image's coordinates, `messageString` (UTF-8, else ISO 8859-1, unless an ECI says otherwise) and a
  `CIQRCodeDescriptor` with the corrected data codewords, version, mask and level. Faces come from Android's
  `android.media.FaceDetector` through JNI ([DeviceFeatures.swift](../../Sources/AndroidJNIServices/DeviceFeatures.swift)),
  which gives the point between the eyes and their distance; a `CIFaceFeature`'s bounds, eye and mouth positions
  are placed from those (the left eye is the one nearer the image's left edge). `CIDetectorMaxFeatureCount` and
  `CIDetectorMinFeatureSize` apply to faces, and `CIDetectorImageOrientation` turns the image upright before it's
  searched, with the features put back in the image as given. Tests can set
  `DeviceFeatureServices.faceDetectionOverride` (UIKitPlatform) to a fake `FaceDetectionService`.

</details>

<details>
<summary>Limits (10 items)</summary>

- **Software only.** No GPU, no Metal: a large blur over a full-screen image takes noticeable time, so render off
  the main thread. `CIContext` options are accepted and ignored; there's no cache between renders. Rendering is
  synchronous: a `CIRenderTask` has finished when `startTask` returns.
- **Memory.** Each step holds its pixels as 16-byte floats, so a blur or color chain over a screen-sized image takes
  tens of megabytes while it renders. Shrinking a large image with `transformed(by:)` renders the source a band at a
  time (about 64 MB at most), but steps under the transform (a blur of the full-size photo) are still rendered
  whole for each band. This hasn't been measured on a device.
- **sRGB only.** Images and colors are taken as sRGB, whatever color space they name; `matchedToWorkingSpace(from:)`
  and `matchedFromWorkingSpace(to:)` return the image unchanged, and `colorSpace` is device RGB. HDR options are
  accepted and do nothing: renders are clamped to 0...1 except into float destinations with `isClamped` off.
- **Some filters.** Only the filters above exist (`CIFilter(name:)` returns nil for the rest), and a registered
  filter you get from `CIFilter(name:)` passes its inputs to the constructor's filter rather than being it. The
  looks follow the usual formulas rather than Apple's tuning, so colors can differ slightly from iOS: the
  `CIPhotoEffect...` filters are approximations, `CIToneCurve` joins its points with straight lines rather than a
  spline, `CICheckerboardGenerator` and `CIStripesGenerator` ignore `inputSharpness` (edges are hard), the vignettes'
  falloff curves are this module's own, and `CIRandomGenerator`'s noise isn't iOS's.
- **RAW is what the decoder gives.** `CIRAWFilter` works on the image the platform decoder has already developed, so
  noise reduction, highlight recovery, lens correction, local tone mapping, moire reduction, despeckle and detail
  report not supported and those amounts, the neutral temperature, tint and point, the shadow and draft settings are
  kept without an effect. `properties` is empty and `previewImage` and the mattes are nil (the decoder returns no
  metadata or auxiliary images); `supportedCameraModels` is empty, as support depends on the device's decoder;
  `downloadResources` completes at once. With no decoder (Linux hosts) both initializers return nil.
- **GL textures are copied.** Core Image renders on the CPU, so a texture image is a copy of the texture's pixels
  when the image was made (later drawing into the texture doesn't change it), and both need a current EGL context
  (without one, and on Linux hosts, the image is clear, of the size asked for, and rendering into the destination
  throws). OpenGL ES is looked up in the system's libraries when a texture is first used, so Core Image doesn't link
  it. A destination with a `blendKernel` reads the texture's pixels back before blending. The texture must
  be RGBA (other formats read as what `glReadPixels` gives for `GL_RGBA`); `target` must be `GL_TEXTURE_2D`.
  `CIRAWFilter.orientation` turns the decoded image, which the platform decoder may already have turned upright.
- **Not written yet, so they trap:** the depth-blur filters, `regionOfInterest(for:in:)`,
  `serializedXMP(from:inputImageExtent:)`, `CIImage(imageProvider:...)`, and everything that takes a `CVPixelBuffer`,
  `CGImageSource` or AVFoundation depth data and mattes.
  `CIFilter`'s typed builders (`CIFilter.gaussianBlur()`) aren't there; use names and keys. Image processor kernels
  get one region for all of an input's ROI tiles.
- **Detectors find QR codes and faces only.** `CIDetector(ofType:)` returns nil for rectangles and text, as iOS
  does for a type it doesn't know. Faces are found upright and frontal (Android's detector): no `faceAngle`, smiles,
  closed eyes or tracking IDs, and the mouth and face bounds are estimated from the eyes. Images are searched at
  most 1024 pixels on a side for faces and 4096 for QR codes (larger ones are shrunk), and without the services
  (`hasCode` doesn't matter: the detector is a framework class; `NDKPlatform.servicesFactory = nil`, or off Android)
  there are no faces. QR codes must be printed dark on light, not mirrored, and the accuracy option is ignored:
  every search is thorough. Micro QR codes aren't read.
- **Not available on Android** (a compile error that says why): custom kernels (`CIKernel(source:)`, the Metal
  initializers, `kernels(withMetalString:)`), as Android has no compiler for Core Image's GPU kernels (use
  `CIImageProcessorKernel`), and everything that takes Metal objects (`CIContext(mtlDevice:)`,
  `CIImage(mtlTexture:options:)`, `CIRenderDestination(mtlTexture:commandBuffer:)` and the like), and `IOSurface`,
  Apple's shared GPU memory (Android's `AHardwareBuffer` is a different API).
- **Encoding.** JPEG and PNG come from the platform (Android's `Bitmap.compress`); on Linux hosts and in tests
  there's no encoder and they return nil. TIFF is written here, uncompressed with premultiplied alpha. HEIF returns
  nil, and the HEIF, 10-bit HEIF and OpenEXR methods that throw do.

</details>
