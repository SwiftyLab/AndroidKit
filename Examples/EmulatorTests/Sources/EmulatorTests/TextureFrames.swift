#if os(Android)
import Compositor
import NDKPlatform
import Rasterizer
import UIKit
import UIKitPlatform

/// The host checks both texture colors on each tap. Keep a stable
/// ID and extent so the second frame has to replace the first upload in place.
@MainActor
func showTextureFrames(in window: UIWindow) async throws {
    guard let platform = Platforms.current as? NDKPlatform, let display = platform.display else {
        throw CheckFailure(module: "Texture display")
    }
    let scene = UIViewController()
    window.rootViewController = scene
    let next = UIControl(frame: window.bounds)
    scene.view.addSubview(next)
    var version = 1
    next.addAction(UIAction { _ in version += 1 }, for: .touchUpInside)

    let width = Float(display.width), height = Float(display.height)
    let colors: [[UInt8]] = [[255, 0, 0, 255], [0, 255, 0, 255]]
    for (index, pixels) in colors.enumerated() {
        let bitmap = Bitmap(width: 1, height: 1, pixels: pixels)
        let texture = Texture(id: UInt64.max - 1, version: index + 1, bitmap: bitmap)
        // An independent texture in the same batch must not suppress the updated tile.
        let border = Texture(id: UInt64.max - 2, version: index + 1,
                             bitmap: Bitmap(width: 1, height: 1, pixels: colors[1 - index]))
        let outline = DrawItem(transform: .identity,
                               rect: SIMD4(0, height / 4, width, height / 2), color: .white,
                               fill: .texture(border, uv: SIMD4(0, 0, 1, 1)))
        let area = SIMD4<Float>(width / 4, height / 4, width / 2, height / 2)
        let tile = DrawItem(transform: .identity, rect: area, color: .white,
                            fill: .texture(texture, uv: SIMD4(0, 0, 1, 1)))
        // A UIKit layout pass can redraw the window while the host samples the surface.
        report("screen texture-\(index + 1)")
        while version == index + 1 {
            platform.present([outline, tile], clear: .black)
            try await Task.sleep(nanoseconds: 80_000_000)
        }
    }
}
#endif
