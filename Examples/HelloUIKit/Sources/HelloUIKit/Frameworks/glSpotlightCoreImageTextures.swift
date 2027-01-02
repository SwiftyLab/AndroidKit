import CoreImage
import GLKit
import UIKit

/// Core Image with OpenGL ES textures: a gradient rendered into a texture through `CIRenderDestination(glTexture:)`,
/// then read back as an image with `CIImage(texture:size:flipped:colorSpace:)` and shown.
final class GlSpotlightTexturesViewController: UIViewController {
    private let imageView = UIImageView()
    private let status = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Core Image textures"
        view.backgroundColor = .systemBackground
        imageView.contentMode = .scaleAspectFit
        imageView.layer.magnificationFilter = .nearest
        status.numberOfLines = 0
        status.font = .preferredFont(forTextStyle: .callout)
        let stack = UIStackView(arrangedSubviews: [imageView, status])
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor),
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            imageView.heightAnchor.constraint(equalToConstant: 200),
        ])
        roundTrip()
    }

    private func roundTrip() {
        #if os(Android) || os(iOS)
        guard let context = EAGLContext(api: .openGLES2) else {
            status.text = "No OpenGL ES context"
            return
        }
        EAGLContext.setCurrent(context)
        defer { EAGLContext.setCurrent(nil) }
        let size = 64
        var texture: GLuint = 0
        glGenTextures(1, &texture)
        glBindTexture(GLenum(GL_TEXTURE_2D), texture)
        glTexImage2D(GLenum(GL_TEXTURE_2D), 0, GL_RGBA, GLsizei(size), GLsizei(size), 0, GLenum(GL_RGBA), GLenum(GL_UNSIGNED_BYTE), nil)
        glBindTexture(GLenum(GL_TEXTURE_2D), 0)
        defer { glDeleteTextures(1, &texture) }

        let gradient = CIFilter(name: "CILinearGradient", parameters: [
            "inputPoint0": CIVector(x: 0, y: 0), "inputColor0": CIColor(red: 0.9, green: 0.2, blue: 0.3),
            "inputPoint1": CIVector(x: CGFloat(size), y: CGFloat(size)), "inputColor1": CIColor(red: 0.2, green: 0.4, blue: 1),
        ])?.outputImage ?? CIImage(color: .red)
        let ciContext = CIContext(eaglContext: context)
        let destination = CIRenderDestination(glTexture: texture, target: GLenum(GL_TEXTURE_2D), width: size, height: size)
        do {
            _ = try ciContext.startTask(toRender: gradient, to: destination)
        } catch {
            status.text = "Rendering into the texture failed: \(error.localizedDescription)"
            return
        }
        let readBack = CIImage(texture: texture, size: CGSize(width: size, height: size), flipped: false, colorSpace: nil)
        if let cgImage = ciContext.createCGImage(readBack, from: readBack.extent) {
            imageView.image = UIImage(cgImage: cgImage)
        }
        status.text = "Rendered a gradient into GL texture \(texture) with CIRenderDestination(glTexture:), then read it back with CIImage(texture:) (\(Int(readBack.extent.width))×\(Int(readBack.extent.height)))."
        #else
        status.text = "OpenGL ES isn't available here"
        #endif
    }
}
