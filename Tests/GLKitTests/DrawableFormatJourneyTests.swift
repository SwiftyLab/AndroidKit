import GLKit
import Testing

@MainActor @Suite(.sharedState) struct DrawableFormatJourneyTests {
    private final class Surface: GLKView {
        var discarded = 0
        override func deleteDrawable() {
            discarded += 1
            super.deleteDrawable()
        }
    }

    @Test func onlyChangesToFramebufferFormatsDiscardTheDrawable() throws {
        let saved = EAGLContext.current()
        defer { EAGLContext.setCurrent(saved) }
        let context = try #require(EAGLContext(api: .openGLES3))
        let frame = CGRect(x: 0, y: 0, width: 8, height: 6)
        let view = Surface(frame: frame, context: context)
        defer { view.deleteDrawable(); view.context = nil }
        view.contentScaleFactor = 2
        view.bindDrawable()
        let original = view.discarded
        view.drawableColorFormat = .RGB565
        view.drawableColorFormat = .RGB565
        view.drawableStencilFormat = .format8
        view.drawableStencilFormat = .format8
        view.drawableMultisample = .multisample4X
        view.drawableMultisample = .multisample4X
        #expect(view.discarded == original + 3)
        #expect(view.drawableWidth == 16 && view.drawableHeight == 12)
        view.drawableColorFormat = .RGBA8888
        view.drawableStencilFormat = .formatNone
        view.drawableMultisample = .multisampleNone
        #expect(view.discarded == original + 6)
        let snapshot = try #require(view.snapshot.cgImage)
        #expect(snapshot.width == 16 && snapshot.height == 12)
    }
}
