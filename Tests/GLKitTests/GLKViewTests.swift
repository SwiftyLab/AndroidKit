@testable import GLKit
import Testing
import UIKitPlatform

/// A surface that records where GLKit puts it.
private final class FakeSurface: GLSurfaceHandle {
    var frames: [(Int, Int, Int, Int)] = []
    var visible: [Bool] = []
    var destroyed = false
    var onSurface: ((UnsafeMutableRawPointer?) -> Void)?
    var onResize: ((Int, Int) -> Void)?
    func setFrame(x: Int, y: Int, width: Int, height: Int) { frames.append((x, y, width, height)) }
    func setVisible(_ visible: Bool) { self.visible.append(visible) }
    func destroy() { destroyed = true }
}

private final class FakeSurfaces: GLSurfaceServices {
    var made: [FakeSurface] = []
    func makeSurface() -> (any GLSurfaceHandle)? {
        let surface = FakeSurface()
        made.append(surface)
        return surface
    }
}

private final class Drawer: NSObject, GLKViewDelegate {
    var rects: [CGRect] = []
    func glkView(_ view: GLKView, drawIn rect: CGRect) { rects.append(rect) }
}

private final class CountingView: GLKView {
    var draws = 0
    override func draw(_ rect: CGRect) { draws += 1 }
}

private final class Updater: NSObject, GLKViewControllerDelegate {
    var updates = 0
    var pauses: [Bool] = []
    func glkViewControllerUpdate(_ controller: GLKViewController) { updates += 1 }
    func glkViewController(_ controller: GLKViewController, willPause pause: Bool) { pauses.append(pause) }
}

private final class SelectorController: GLKViewController, SelectorResponding {
    var updates = 0
    var draws = 0
    func responds(to selector: Selector) -> Bool { selector == "update" }
    func perform(_ selector: Selector, with sender: Any?) { if selector == "update" { updates += 1 } }
    override func glkView(_ view: GLKView, drawIn rect: CGRect) { draws += 1 }
}

@Suite struct GLKitValueTests {
    @Test func enumsKeepIOSRawValues() {
        #expect(GLKViewDrawableColorFormat.SRGBA8888.rawValue == 2)
        #expect(GLKViewDrawableDepthFormat.format24.rawValue == 2)
        #expect(GLKViewDrawableStencilFormat.format8.rawValue == 1)
        #expect(GLKViewDrawableMultisample.multisample4X.rawValue == 1)
        #expect(GLKTextureTarget.target2D.rawValue == 0x0DE1 && GLKTextureTarget.targetCubeMap.rawValue == 0x8513)
        #expect(GLKVertexAttrib.texCoord1.rawValue == 4)
        #expect(GLKTextureInfoOrigin(rawValue: 2) == .bottomLeft)
        let raw: GLint = GLKFogMode.linear.rawValue
        #expect(raw == 2)
    }

    @Test func textureLoaderErrorsBridgeToNSError() {
        let error = GLKTextureLoaderError(.invalidEAGLContext)
        #expect(GLKTextureLoaderError.errorDomain == GLKTextureLoaderErrorDomain)
        #expect((error as NSError).code == 17)
        #expect(GLKTextureLoaderError.Code(rawValue: 6) == .cubeMapInvalidNumFiles)
        switch error as any Error {
        case GLKTextureLoaderError.invalidEAGLContext: break
        default: Issue.record("the code doesn't match")
        }
    }

    @Test func loadingWithoutACurrentContextFails() {
        EAGLContext.setCurrent(nil)
        let image = UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2)).image { _ in }.cgImage!
        #expect(throws: GLKTextureLoaderError.self) { try GLKTextureLoader.texture(with: image, options: nil) }
        #expect(throws: GLKTextureLoaderError.self) { try GLKTextureLoader.cubeMap(withContentsOfFiles: ["a"], options: nil) }
    }

    @Test func contexts() {
        #expect(EAGLContext(api: .openGLES1) == nil)
        let context = EAGLContext(api: .openGLES3)!
        let shared = EAGLContext(api: .openGLES2, sharegroup: context.sharegroup)!
        #expect(shared.sharegroup === context.sharegroup && shared.api == .openGLES2)
        #expect(EAGLContext.setCurrent(context))
        #expect(EAGLContext.current() === context)
        EAGLContext.setCurrent(nil)
        #expect(EAGLContext.current() == nil)
        var major: UInt32 = 0, minor: UInt32 = 0
        EAGLGetVersion(&major, &minor)
        #expect(major == 3 && minor == 0)
    }
}

@MainActor @Suite(.serialized, .sharedState) struct GLKViewTests {
    @Test func displayCallsTheDelegateWithTheBounds() {
        let view = GLKView(frame: CGRect(x: 0, y: 0, width: 100, height: 50), context: EAGLContext(api: .openGLES2)!)
        let drawer = Drawer()
        view.delegate = drawer
        view.contentScaleFactor = 2
        #expect(view.drawableWidth == 200 && view.drawableHeight == 100)
        view.display()
        #expect(drawer.rects == [CGRect(x: 0, y: 0, width: 100, height: 50)])
        // A subclass draws in draw(_:) instead.
        let counting = CountingView(frame: CGRect(x: 0, y: 0, width: 10, height: 10), context: EAGLContext(api: .openGLES2)!)
        counting.display()
        #expect(counting.draws == 1)
        // Without a context, or a size, nothing draws.
        let empty = GLKView(frame: CGRect(x: 0, y: 0, width: 10, height: 10))
        empty.delegate = drawer
        empty.display()
        #expect(drawer.rects.count == 1)
    }

    @Test func setNeedsDisplayDisplaysAtTheNextDisplayPass() {
        let view = CountingView(frame: CGRect(x: 0, y: 0, width: 10, height: 10), context: EAGLContext(api: .openGLES2)!)
        view.layer.displayIfNeeded()
        let before = view.draws
        view.setNeedsDisplay()
        #expect(view.layer.needsDisplay())
        view.layer.displayIfNeeded()
        #expect(view.draws == before + 1)
        view.enableSetNeedsDisplay = false
        view.setNeedsDisplay()
        #expect(!view.layer.needsDisplay())
    }

    @Test func snapshotIsTheDrawableSize() {
        let view = GLKView(frame: CGRect(x: 0, y: 0, width: 30, height: 20), context: EAGLContext(api: .openGLES2)!)
        view.contentScaleFactor = 2
        let image = view.snapshot
        #expect(image.size == CGSize(width: 30, height: 20) && image.scale == 2)
    }

    @Test func theSurfaceFollowsTheViewInItsWindow() throws {
        let surfaces = FakeSurfaces()
        GLSurfaceServicesOverride.surfaces = surfaces
        defer { GLSurfaceServicesOverride.surfaces = nil }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.isHidden = false
        defer { window.isHidden = true }
        let view = GLKView(frame: CGRect(x: 10, y: 20, width: 100, height: 50), context: EAGLContext(api: .openGLES2)!)
        #expect(surfaces.made.isEmpty)
        window.addSubview(view)
        view.layoutIfNeeded()
        let surface = try #require(surfaces.made.first)
        let scale = window.screen.scale
        let last = try #require(surface.frames.last)
        let pixels = { (points: CGFloat) in Int((points * scale).rounded()) }
        #expect(last == (pixels(10), pixels(20), pixels(100), pixels(50)))
        #expect(surface.visible.last == true)
        view.isHidden = true
        view.layoutSubviews()
        #expect(surface.visible.last == false)
        // A new surface asks for a display.
        view.isHidden = false
        view.layer.displayIfNeeded()
        surface.onSurface?(nil)
        view.removeFromSuperview()
        #expect(surfaces.made.count == 1)
    }

    @Test func controllerViewIsAGLKViewDrawnByTheController() throws {
        let controller = SelectorController()
        let view = try #require(controller.view as? GLKView)
        #expect(view.delegate === controller)
        view.context = EAGLContext(api: .openGLES2)
        view.frame = CGRect(x: 0, y: 0, width: 10, height: 10)
        controller._frame(at: 1)
        #expect(controller.updates == 1 && controller.draws == 1 && controller.framesDisplayed == 1)
        controller._frame(at: 1.5)
        #expect(controller.timeSinceLastUpdate == 0.5 && controller.timeSinceLastDraw == 0.5)
    }

    @Test func controllerRunsAtTheDisplaysRate() {
        let controller = GLKViewController()
        let display = UIScreen.main.maximumFramesPerSecond
        controller.preferredFramesPerSecond = display
        #expect(controller.framesPerSecond == display)
        controller.preferredFramesPerSecond = display * 2
        #expect(controller.framesPerSecond == display)
        controller.preferredFramesPerSecond = display / 2
        #expect(controller.framesPerSecond == display / 2)
        controller.preferredFramesPerSecond = display * 2 / 3
        #expect(controller.framesPerSecond == display / 2)
    }

    @Test func controllerFramesComeFromTheDisplayLink() throws {
        let controller = GLKViewController()
        let updater = Updater()
        controller.delegate = updater
        controller.preferredFramesPerSecond = UIScreen.main.maximumFramesPerSecond
        let view = try #require(controller.view as? GLKView)
        view.context = EAGLContext(api: .openGLES2)
        controller.viewDidAppear(false)
        let frame = 1.0 / Double(UIScreen.main.maximumFramesPerSecond)
        CADisplayLink._tick(timestamp: 100, duration: frame)
        CADisplayLink._tick(timestamp: 100 + frame, duration: frame)
        #expect(updater.updates == 2 && controller.framesDisplayed == 2)
        controller.isPaused = true
        #expect(updater.pauses == [true])
        CADisplayLink._tick(timestamp: 100 + 2 * frame, duration: frame)
        #expect(updater.updates == 2)
        controller.isPaused = false
        CADisplayLink._tick(timestamp: 100 + 3 * frame, duration: frame)
        #expect(updater.updates == 3 && updater.pauses == [true, false])
        // The first update after resuming reports no time since the last.
        #expect(controller.timeSinceLastUpdate == 0)
        controller.viewDidDisappear(false)
        CADisplayLink._tick(timestamp: 100 + 4 * frame, duration: frame)
        #expect(updater.updates == 3)
    }
}
