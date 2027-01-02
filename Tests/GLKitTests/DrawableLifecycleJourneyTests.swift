import Testing
@testable import GLKit

@MainActor @Suite(.serialized, .sharedState) struct DrawableLifecycleJourneyTests {
    private final class Scene: NSObject, GLKViewControllerDelegate, GLKViewDelegate {
        var updates = 0
        var drawn: [CGRect] = []

        func glkViewControllerUpdate(_ controller: GLKViewController) { updates += 1 }

        func glkView(_ view: GLKView, drawIn rect: CGRect) {
            drawn.append(rect)
            #if os(Android)
            glClearColor(0, 1, 0, 1)
            glClear(GLbitfield(GL_COLOR_BUFFER_BIT))
            #endif
        }
    }

    @Test func decodedControllerRebuildsAndRedrawsAfterPause() throws {
        let saved = EAGLContext.current()
        defer { EAGLContext.setCurrent(saved) }
        let controller = try #require(GLKViewController(coder: NSCoder()))
        let view = try #require(GLKView(coder: NSCoder()))
        view.frame = CGRect(x: 0, y: 0, width: 18, height: 12)
        view.contentScaleFactor = 1
        view.context = try #require(EAGLContext(api: .openGLES3))
        defer {
            view.deleteDrawable()
            view.context = nil
        }
        controller.view = view
        let scene = Scene()
        controller.delegate = scene
        view.delegate = scene
        #expect(controller.timeSinceFirstResume == 0 && controller.timeSinceLastResume == 0)
        controller.isPaused = true
        controller.isPaused = false
        controller._frame(at: 1)
        controller._frame(at: 1.25)
        #expect(scene.updates == 2 && scene.drawn == [view.bounds, view.bounds])
        #expect(controller.timeSinceLastDraw == 0.25 && controller.timeSinceLastUpdate == 0.25)
        controller.isPaused = true
        view.deleteDrawable()
        view.drawableDepthFormat = .format24
        view.frame = CGRect(x: 0, y: 0, width: 24, height: 16)
        view.layer.displayIfNeeded()
        view.enableSetNeedsDisplay = false
        view.setNeedsDisplay(view.bounds)
        #expect(!view.layer.needsDisplay())
        view.enableSetNeedsDisplay = true
        view.setNeedsDisplay(CGRect(x: 2, y: 3, width: 4, height: 5))
        #expect(view.layer.needsDisplay())
        view.layer.displayIfNeeded()
        #expect(scene.drawn.last == view.bounds && scene.updates == 2)
        controller.isPaused = false
        controller._frame(at: 5)
        #expect(controller.framesDisplayed == 3 && scene.updates == 3)
        #expect(controller.timeSinceLastDraw == 0 && controller.timeSinceLastUpdate == 0)
        #expect(controller.timeSinceFirstResume >= 0 && controller.timeSinceLastResume >= 0)
        let snapshot = try #require(view.snapshot.cgImage)
        #expect(snapshot.width == 24 && snapshot.height == 16)
        #if os(Android)
        #expect(Array(snapshot.bitmap.pixels.prefix(4)) == [0, 255, 0, 255])
        #expect(Array(snapshot.bitmap.pixels.suffix(4)) == [0, 255, 0, 255])
        #endif
    }
}
