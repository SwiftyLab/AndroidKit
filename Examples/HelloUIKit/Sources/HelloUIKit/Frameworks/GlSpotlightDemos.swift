import UIKit

extension FrameworkDemo {
    /// This group's demos, listed on the Frameworks screen.
    @MainActor static var glSpotlight: [FrameworkDemo] {
        [
            FrameworkDemo(
                title: "GLKit: 3D math",
                subtitle: "A cube turned with quaternions and projected with GLKMatrix4",
                make: { GlSpotlightCubeViewController() }
            ),
            FrameworkDemo(
                title: "GLKit: matrix stack",
                subtitle: "An orrery whose transforms are pushed and popped on GLKMatrixStack",
                make: { GlSpotlightOrreryViewController() }
            ),
            FrameworkDemo(
                title: "GLKit: OpenGL ES view",
                subtitle: "A GLKViewController's frame loop turning a shaded triangle in a GLKView",
                make: { GlSpotlightDrawingViewController() }
            ),
            FrameworkDemo(
                title: "GLKit: effects",
                subtitle: "A cube lit by GLKBaseEffect, per vertex or per pixel, with a second light and fog",
                make: { GlSpotlightEffectsViewController() }
            ),
            FrameworkDemo(
                title: "Core Image: OpenGL ES textures",
                subtitle: "A gradient rendered into a texture, then read back as a CIImage",
                make: { GlSpotlightTexturesViewController() }
            ),
            FrameworkDemo(
                title: "Spotlight: index and search",
                subtitle: "Index notes, then search them with CSUserQuery and query strings",
                make: { GlSpotlightSearchViewController() }
            ),
        ]
    }
}
