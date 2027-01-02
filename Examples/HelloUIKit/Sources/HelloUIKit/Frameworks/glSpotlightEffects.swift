import GLKit
import UIKit

/// GLKit's effects: a cube lit by GLKBaseEffect, turning 30 times a second. Switches pick per-pixel lighting, a
/// second colored light and linear fog; the slider sets the material's shininess.
final class GlSpotlightEffectsViewController: UIViewController {
    private let renderer = GlSpotlightLitCubeController()
    private let perPixel = UISwitch()
    private let secondLight = UISwitch()
    private let fog = UISwitch()
    private let shininess = UISlider()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        perPixel.addAction(UIAction { [weak self] _ in self?.renderer.perPixel = self?.perPixel.isOn ?? false }, for: .valueChanged)
        secondLight.addAction(UIAction { [weak self] _ in self?.renderer.secondLight = self?.secondLight.isOn ?? false }, for: .valueChanged)
        fog.addAction(UIAction { [weak self] _ in self?.renderer.fog = self?.fog.isOn ?? false }, for: .valueChanged)
        shininess.minimumValue = 1
        shininess.maximumValue = 128
        shininess.value = 24
        shininess.addAction(UIAction { [weak self] _ in self?.renderer.shininess = self?.shininess.value ?? 24 }, for: .valueChanged)

        addChild(renderer)
        let canvas = renderer.view!
        let stack = UIStackView(arrangedSubviews: [canvas, row("Per-pixel lighting", perPixel), row("Second light", secondLight),
                                                   row("Linear fog", fog), label("Shininess"), shininess])
        stack.axis = .vertical
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor),
            canvas.heightAnchor.constraint(equalToConstant: 260),
        ])
        renderer.didMove(toParent: self)
    }

    private func label(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = .preferredFont(forTextStyle: .subheadline)
        return label
    }

    private func row(_ text: String, _ toggle: UISwitch) -> UIStackView {
        let row = UIStackView(arrangedSubviews: [label(text), toggle])
        row.spacing = 8
        return row
    }
}

/// Draws the cube with a GLKBaseEffect: positions and normals at GLKVertexAttrib's indexes.
final class GlSpotlightLitCubeController: GLKViewController, GLKViewControllerDelegate {
    var perPixel = false
    var secondLight = false
    var fog = false
    var shininess: Float = 24
    private let effect = GLKBaseEffect()
    private var angle: Float = 0
    private var vertexArray: GLuint = 0
    private var vertexBuffer: GLuint = 0

    override func viewDidLoad() {
        super.viewDidLoad()
        guard let glView = view as? GLKView, let context = EAGLContext(api: .openGLES3) ?? EAGLContext(api: .openGLES2) else { return }
        glView.context = context
        glView.drawableDepthFormat = .format24
        glView.drawableMultisample = .multisample4X
        preferredFramesPerSecond = 30
        delegate = self
        EAGLContext.setCurrent(context)

        effect.light0.enabled = GLboolean(1)
        effect.light0.position = GLKVector4Make(1, 1, 2, 0)
        effect.light0.diffuseColor = GLKVector4Make(1, 0.95, 0.85, 1)
        effect.light0.specularColor = GLKVector4Make(1, 1, 1, 1)
        effect.light1.position = GLKVector4Make(-2, -1, 1, 1)
        effect.light1.diffuseColor = GLKVector4Make(0.2, 0.4, 1, 1)
        effect.material.diffuseColor = GLKVector4Make(0.9, 0.45, 0.3, 1)
        effect.material.specularColor = GLKVector4Make(0.8, 0.8, 0.8, 1)
        effect.fog.mode = GLKFogMode.linear.rawValue
        effect.fog.color = GLKVector4Make(0.12, 0.12, 0.16, 1)
        effect.fog.start = 3
        effect.fog.end = 6
        setUpGL()
    }

    func glkViewControllerUpdate(_ controller: GLKViewController) {
        angle += Float(timeSinceLastUpdate) * GLKMathDegreesToRadians(45)
        let aspect = view.bounds.height > 0 ? Float(view.bounds.width / view.bounds.height) : 1
        effect.transform.projectionMatrix = GLKMatrix4MakePerspective(GLKMathDegreesToRadians(50), aspect, 0.1, 20)
        var modelview = GLKMatrix4MakeTranslation(0, 0, -4.5)
        modelview = GLKMatrix4Rotate(modelview, angle, 1, 1, 0)
        effect.transform.modelviewMatrix = modelview
        effect.lightingType = perPixel ? .perPixel : .perVertex
        effect.light1.enabled = GLboolean(secondLight ? 1 : 0)
        effect.fog.enabled = GLboolean(fog ? 1 : 0)
        effect.material.shininess = shininess
    }

    override func glkView(_ view: GLKView, drawIn rect: CGRect) {
        #if os(Android) || os(iOS)
        glClearColor(0.12, 0.12, 0.16, 1)
        glClear(GLbitfield(GL_COLOR_BUFFER_BIT) | GLbitfield(GL_DEPTH_BUFFER_BIT))
        glEnable(GLenum(GL_DEPTH_TEST))
        guard vertexArray != 0 else { return }
        effect.prepareToDraw()
        glBindVertexArray(vertexArray)
        glDrawArrays(GLenum(GL_TRIANGLES), 0, 36)
        glBindVertexArray(0)
        #endif
    }

    private func setUpGL() {
        #if os(Android) || os(iOS)
        // Each face: its normal and two triangles, as x, y, z, nx, ny, nz per vertex.
        let faces: [(normal: (Float, Float, Float), corners: [(Float, Float, Float)])] = [
            ((0, 0, 1), [(-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1)]),
            ((0, 0, -1), [(1, -1, -1), (-1, -1, -1), (-1, 1, -1), (1, 1, -1)]),
            ((1, 0, 0), [(1, -1, 1), (1, -1, -1), (1, 1, -1), (1, 1, 1)]),
            ((-1, 0, 0), [(-1, -1, -1), (-1, -1, 1), (-1, 1, 1), (-1, 1, -1)]),
            ((0, 1, 0), [(-1, 1, 1), (1, 1, 1), (1, 1, -1), (-1, 1, -1)]),
            ((0, -1, 0), [(-1, -1, -1), (1, -1, -1), (1, -1, 1), (-1, -1, 1)]),
        ]
        var vertices: [GLfloat] = []
        for face in faces {
            for index in [0, 1, 2, 0, 2, 3] {
                let c = face.corners[index]
                vertices += [c.0 * 0.8, c.1 * 0.8, c.2 * 0.8, face.normal.0, face.normal.1, face.normal.2]
            }
        }
        glGenVertexArrays(1, &vertexArray)
        glBindVertexArray(vertexArray)
        glGenBuffers(1, &vertexBuffer)
        glBindBuffer(GLenum(GL_ARRAY_BUFFER), vertexBuffer)
        vertices.withUnsafeBytes {
            glBufferData(GLenum(GL_ARRAY_BUFFER), GLsizeiptr($0.count), $0.baseAddress, GLenum(GL_STATIC_DRAW))
        }
        let stride = GLsizei(6 * MemoryLayout<GLfloat>.size)
        glEnableVertexAttribArray(GLuint(GLKVertexAttrib.position.rawValue))
        glVertexAttribPointer(GLuint(GLKVertexAttrib.position.rawValue), 3, GLenum(GL_FLOAT), GLboolean(GL_FALSE), stride, nil)
        glEnableVertexAttribArray(GLuint(GLKVertexAttrib.normal.rawValue))
        glVertexAttribPointer(GLuint(GLKVertexAttrib.normal.rawValue), 3, GLenum(GL_FLOAT), GLboolean(GL_FALSE), stride,
                              UnsafeRawPointer(bitPattern: 3 * MemoryLayout<GLfloat>.size))
        glBindVertexArray(0)
        #endif
    }
}
