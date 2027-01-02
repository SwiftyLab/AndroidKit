[AndroidKit](../../README.md) / [How it works](../how-it-works.md)

# Rendering, animation and drawing

How layers become pixels: drawing off the main thread, the Vulkan renderer and the CPU fallback, and Core Animation's
animations.

On this page:

- [Drawing off the main thread](#drawing-off-the-main-thread)
- [Rendering](#rendering)
- [Animation](#animation)

## Drawing off the main thread

As on iOS, text and drawing work on any thread: making `UIFont`s, measuring and drawing strings
(`NSString`, `NSAttributedString`), `UIGraphicsImageRenderer` and `UIGraphicsBeginImageContext`, PDF contexts,
`UIBezierPath` and `CGContext`, and loading, decoding, tinting and drawing `UIImage`s (assets and symbols
included). Threads can share fonts, colors, images and attributed strings nobody is changing. Anything
mutable (a context, a path, TextKit's `NSTextStorage`, `NSLayoutManager` and `NSTextContainer`) belongs to one
thread at a time, and views and layers to the main one.

<details>
<summary>More about Drawing off the main thread</summary>

- **Per thread**: the graphics context stacks and `UITraitCollection.current` are each thread's own
  ([ThreadState.swift](../../Sources/UIKit/Implemented/Graphics/ThreadState.swift)). Off the main thread the current
  traits are the main screen's until `performAsCurrent(_:)` or a set says otherwise, so a dynamic color there
  doesn't see a view's override (`overrideUserInterfaceStyle`): resolve it first, or pass the view's traits along.
- **Shared, locked**: the font collection and its faces, the image, symbol and color caches, and the screen's
  scale and traits. `FontFace` keeps FreeType, which allows one thread at a time in a face, behind a lock a
  face; HarfBuzz's fonts are immutable and need none; and glyph images have a lock of their own, held only to
  look one up, so a thread whose glyphs are cached never waits for another's rendering. Only reading
  the font list and color sets calls the platform with a lock held.
- **Attributed strings**: in the open-source Foundation that Linux and Android use, two threads reading one
  `NSAttributedString`'s attributes at once can crash (seen on Linux), even if nobody changes it. UIKit takes
  turns reading the strings it's given
  ([SharedAttributedStrings.swift](../../Sources/UIKit/Implemented/Text/SharedAttributedStrings.swift)), so threads can
  measure and draw one that a label shows, or each fill their own `NSTextStorage` or `NSTextParagraph` from it. It
  can't guard an app's own calls (`attributes(at:effectiveRange:)`, `enumerateAttributes`,
  `NSAttributedString(attributedString:)`): give each thread its own copy for those, made before the threads start.

The stress tests ([FontConcurrencyTests](../../Tests/TextEngineTests/FontConcurrencyTests.swift),
[BackgroundDrawingTests](../../Tests/UIKitTests/BackgroundDrawingTests.swift)) compare what many threads make with what one
does. `make test SANITIZE=thread FILTER='FontConcurrencyTests\|BackgroundDrawingTests'` runs them under
ThreadSanitizer, which sees this package's code (FreeType and HarfBuzz too) but not inside Foundation.

</details>

## Rendering

Each frame, the layer tree becomes a draw list of quads that the Vulkan presenter draws, with a CPU renderer to fall
back on.

<details>
<summary>More about Rendering</summary>

Each frame, UIKit's layers are snapshotted into a render tree. The [Compositor](../../Sources/Compositor)
flattens the tree into a draw list of rounded-rect quads (colors, textures, borders, shadows, clips),
which a presenter draws into the window. On Android that is the
[VulkanPresenter](../../Sources/VulkanRenderer/VulkanPresenter.swift): one instanced quad pipeline whose
fragment shader draws rounded rects, border rings, blurred shadows, textures and rounded clips (a radius for
each corner, so a sublayer that clips itself along its parent's rounded corners keeps them), with
textures cached by their compositor ID and version. It's installed through
`NDKPlatform.presenterFactory`. When Vulkan can't start, the log says why
("Vulkan unavailable, falling back to software: …") and the CPU `SoftwareRenderer` takes over, which is
slower: on the emulator HelloUIKit's home screen (1080×2400) takes about 30 ms a frame while the card is dragged,
in debug and release builds alike (it took about 125 ms before the shortcuts below). It fills solid runs a
row at a time, works out the coverage once a row where it can't change (along the straight middle of
rounded rects and shadows), skips clips that cover the whole item, skips the clear under an opaque
full-screen background, copies textures drawn texel for pixel and skips clear texels, all with exactly
the pixels the full per-pixel computation gives (see `SoftwareRendererShortcutTests`).
Vulkan can also fail mid-run: a lost device or surface, a swapchain that can't be rebuilt, a failure after
the frame's image was acquired, or a frame that fails three times running (each failure is retried at
once, so no frame is dropped) make `present` return false, and `NDKPlatform` tears the Vulkan presenter down, draws the
frame again in software and stays in software for the rest of the process ("The vulkan presenter failed:
switching to software rendering"). The presenter draws pre-rotated (in the display's orientation, with the
swapchain's `preTransform` set to the surface's current transform), as Android recommends, so the
compositor doesn't rotate each frame.

Presenting happens on the main thread, so the presenter never waits without a limit for the GPU to finish an
earlier frame or for the display to hand over an image: after 250 ms it gives the frame up ("Vulkan frame
skipped: …"), the app goes on handling events, and `NDKPlatform` draws the frame again at the next vsync.
When Android asks for the window to be redrawn (`onNativeWindowRedrawNeeded`, at launch and after a resize),
the frame is drawn before the callback returns, as Android shows the window right after it.

Android system properties, set with `adb shell setprop <name> <value>` before launching the app, help test
the renderers, accessibility and text input (`adb shell setprop <name> "''"` clears one):

| Property | What it does |
| --- | --- |
| `debug.uikit.renderer` | `software` or `vulkan` forces that presenter. |
| `debug.uikit.vulkan.fail_after` | `N` makes every Vulkan frame from the Nth on fail like a lost device, to try the fallback. |
| `debug.uikit.vulkan.skip_every` | `N` (2 or more) makes every Nth Vulkan frame give up as if the GPU or the display were stuck, to check that it's drawn again. |
| `debug.uikit.frametimes` | `1` logs how long `SoftwareRenderer` takes for each frame ("Software frame: … ms"). |
| `debug.uikit.accessibility` | `1` logs the accessibility tree TalkBack sees, its focus moves and the actions it performs ("Accessibility tree: …"). |
| `debug.uikit.ime` | `1` logs every call the input method makes through the [text input bridge](text.md#text-input), and the thread it came on. |

`make apk VALIDATION=1` packages Khronos' validation layer (the official Android build of
`VVL_VERSION` in the Makefile, downloaded to `Docker/cache/` and checked against its SHA-256) and marks
the APK debuggable. The presenter then enables `VK_LAYER_KHRONOS_validation` and logs its warnings and
errors to logcat as "Vulkan validation warning: …" / "Vulkan validation error: …" (the first 200).
HelloUIKit runs clean under it: home, details and back, dragging the card, backgrounding and
relaunching, and rotating to both landscapes.

A layer with filters (`CALayer._filters`, an Android addition behind SwiftUI's color filters and blur) or an isolated
group (`_isolatesGroup`, behind `compositingGroup` and `drawingGroup`) becomes one draw item holding its own draw
list: the layer and its sublayers are drawn into an image of their own in device pixels, grown by the blur's reach,
the filters run on it in order (a 4×5 color matrix on straight colors, or a Gaussian blur, which an opaque one keeps
to the layer's bounds by repeating their edge), and the result is drawn with the layer's opacity. The Vulkan presenter
draws these groups first, inner groups before outer ones, into offscreen targets it reuses from frame to frame, and
runs each filter as a pass into another target (blurs of more than 6 pixels on a copy halved up to three times);
`SoftwareRenderer` does the same on the CPU ([Filters.swift](../../Sources/Compositor/Filters.swift)). A device
whose window format can't be drawn into and sampled gets its groups drawn on the CPU and uploaded.

The GLSL in `Shaders/` must match the `SDF` shape math in
[SoftwareRenderer.swift](../../Sources/Compositor/SoftwareRenderer.swift) and the filters in Filters.swift. `make shaders` compiles the
shaders to SPIR-V arrays in `Sources/VulkanRenderer/Shaders.swift`, which is checked in, so builds don't
need `glslc`.

Layer contents (`draw(_:)`, images, text) are drawn on the CPU by [Rasterizer](../../Sources/Rasterizer)
through `CGContext`, and uploaded as textures.

</details>

## Animation

Core Animation runs in the frame loop: each frame `CALayer._advanceAnimations` moves time on, and
the render tree is built from presentation values (`presentation()`), so basic, keyframe, spring,
group and transition animations, timing functions, the `CAMediaTiming` properties of animations and the
`beginTime`/`speed`/`timeOffset` of layers (so `layer.speed = 0` pauses a layer tree), delegates,
`CATransaction` completions and implicit actions behave as on iOS. Shape layers (with
`strokeStart`/`strokeEnd`), gradient layers (axial, radial, conic) and replicator layers are drawn on the
CPU, as are text layers (see [CoreText and text layers](../frameworks/coretext.md#coretext-and-text-layers)); a 3D `m34` perspective is drawn projectively by both renderers.

<details>
<summary>More about Animation</summary>

A layer's `mask` clips to the mask's frame and corner radius, except that a gradient layer masked by a shape
layer (with no transform of its own) shows only where the shape draws, as SwiftUI's gradient-filled and
gradient-stroked shapes need.
[UIView+Animation.swift](../../Sources/UIKit/Implemented/Views/UIView+Animation.swift) maps UIView's block
API onto layer animations (additive for position, bounds and transform, so interrupted animations
blend), including springs, keyframes, transitions and `perform(.delete)`;
[UIViewPropertyAnimator](../../Sources/UIKit/Implemented/Animation/UIViewPropertyAnimator.swift) drives the
same animations by fraction for scrubbing, pausing and reversing. When no frames come (headless tests, or
the app's frame loop stopped), a main-queue timer advances the animations instead, so they and their
completions still end on time. Views that animate without `.allowUserInteraction` don't take touches until
they finish, as on iOS; UIKit's own menus, swipe actions and list updates pass that option.
`UIVisualEffectView` blurs what's behind it: the Vulkan presenter splits the frame's render pass at the
effect, copies the drawn frame into a half-size mipmapped texture and samples it with a tent filter
(the software renderer blurs the pixels directly). [UIVisualEffectView.swift](../../Sources/UIKit/Implemented/Views/UIVisualEffectView.swift)
has the blur materials' tints, and approximates `UIGlassEffect` as a light, saturated blur with a hairline
light rim and a soft shadow drawn only outside the shape (the compositor knocks the shape out of the shadow, so
it never shows through the translucent material); the effect takes the view's corners whether or not it masks to bounds, as on iOS.
`UIButton.Configuration.glass()` and `.clearGlass()` draw the same glass behind label-colored content. Themes without
glass, such as `.material`, draw surfaces of their own instead ([Controls in themes](themes-and-controls.md#controls-in-themes)).
[UIDynamics.swift](../../Sources/UIKit/Implemented/Animation/UIDynamics.swift) is a small rigid-body solver
for `UIDynamicAnimator` and its behaviors, stepped from a display link in 1/120 s substeps (one on the first frame, two in a 1/60 s frame whatever the
timestamps' rounding), with
`resistance` damping as iOS does it. `UIFieldBehavior`'s fields follow the force laws, default falloffs and minimum
radius measured on iOS (a spring field pulls with a force of `strength` × distance), except noise and turbulence,
which are smooth pseudo-random fields of their own. The HelloUIKit example has
[AnimationDemoViewController](../../Examples/HelloUIKit/Sources/HelloUIKit/AnimationDemoViewController.swift),
showing each of these.

</details>
