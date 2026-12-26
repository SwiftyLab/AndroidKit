import GLKit
import UIKit

/// OpenGL ES drawing in a GLKView: a child GLKViewController turns a colored triangle 30 times a second. Its update
/// step advances the angle and builds the transform with GLKMatrix4; its view's delegate draws with ES 3 shaders. The
/// slider sets the clear color's hue, the switch pauses the frame loop, and "Snapshot" reads the drawing back as a
/// UIImage.
final class GlSpotlightDrawingViewController: UIViewController {
    private let renderer = GlSpotlightTriangleController()
    private let hue = UISlider()
    private let running = UISwitch()
    private let readout = UILabel()
    private let snapshot = UIImageView()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        readout.numberOfLines = 0
        readout.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        hue.value = 0.6
        hue.addAction(UIAction { [weak self] _ in self?.renderer.hue = CGFloat(self?.hue.value ?? 0) }, for: .valueChanged)
        running.isOn = true
        running.addAction(UIAction { [weak self] _ in self?.renderer.isPaused = !(self?.running.isOn ?? true) }, for: .valueChanged)
        renderer.onFrame = { [weak self] in self?.showStatus() }
        snapshot.contentMode = .scaleAspectFit
        snapshot.backgroundColor = .secondarySystemBackground
        snapshot.layer.cornerRadius = 8
        snapshot.clipsToBounds = true

        var config = UIButton.Configuration.bordered()
        config.title = "Snapshot"
        let take = UIButton(configuration: config)
        take.addAction(UIAction { [weak self] _ in self?.takeSnapshot() }, for: .primaryActionTriggered)

        addChild(renderer)
        let canvas = renderer.view!
        let runRow = UIStackView(arrangedSubviews: [label("Frame loop"), running])
        runRow.spacing = 8
        let snapRow = UIStackView(arrangedSubviews: [take, snapshot])
        snapRow.spacing = 12
        snapRow.alignment = .center
        let stack = UIStackView(arrangedSubviews: [canvas, label("Clear color hue"), hue, runRow, snapRow, readout])
        stack.axis = .vertical
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor),
            canvas.heightAnchor.constraint(equalToConstant: 240),
            snapshot.widthAnchor.constraint(equalToConstant: 96),
            snapshot.heightAnchor.constraint(equalToConstant: 64),
        ])
        renderer.didMove(toParent: self)
        showStatus()
    }

    private func label(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = .preferredFont(forTextStyle: .subheadline)
        return label
    }

    private func takeSnapshot() {
        guard let glView = renderer.view as? GLKView else { return }
        snapshot.image = glView.snapshot
    }

    private func showStatus() {
        guard let glView = renderer.view as? GLKView else { return }
        readout.text = "drawable \(glView.drawableWidth) × \(glView.drawableHeight) px, "
            + "\(renderer.framesDisplayed) frames at \(renderer.framesPerSecond) fps\n"
            + "OpenGL ES \(renderer.apiName), \(renderer.isPaused ? "paused" : "running")"
    }
}

/// The GLKViewController that owns the context and the GL objects.
final class GlSpotlightTriangleController: GLKViewController, GLKViewControllerDelegate {
    var hue: CGFloat = 0.6
    var onFrame: (() -> Void)?
    private(set) var apiName = "none"
    private var angle: Float = 0
    private var transform = GLKMatrix4Identity
    private var program: GLuint = 0
    private var transformLocation: GLint = -1
    private var vertexArray: GLuint = 0
    private var vertexBuffer: GLuint = 0

    override func viewDidLoad() {
        super.viewDidLoad()
        guard let glView = view as? GLKView,
              let context = EAGLContext(api: .openGLES3) ?? EAGLContext(api: .openGLES2)
        else { return }
        apiName = context.api == .openGLES3 ? "3.0" : "2.0"
        glView.context = context
        glView.drawableMultisample = .multisample4X
        preferredFramesPerSecond = 30
        delegate = self
        EAGLContext.setCurrent(context)
        setUpGL()
    }

    func glkViewControllerUpdate(_ controller: GLKViewController) {
        angle += Float(timeSinceLastUpdate) * GLKMathDegreesToRadians(90)
        let aspect = view.bounds.height > 0 ? Float(view.bounds.width / view.bounds.height) : 1
        transform = GLKMatrix4Multiply(GLKMatrix4MakeScale(1 / max(aspect, 1), min(aspect, 1), 1), GLKMatrix4MakeZRotation(angle))
        if framesDisplayed % 15 == 0 { onFrame?() }
    }

    func glkViewController(_ controller: GLKViewController, willPause pause: Bool) {
        onFrame?()
    }

    override func glkView(_ view: GLKView, drawIn rect: CGRect) {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        UIColor(hue: hue, saturation: 0.35, brightness: 0.25, alpha: 1).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        #if os(Android) || os(iOS)
        glClearColor(GLfloat(red), GLfloat(green), GLfloat(blue), 1)
        glClear(GLbitfield(GL_COLOR_BUFFER_BIT))
        guard program != 0 else { return }
        glUseProgram(program)
        var matrix = transform
        withUnsafePointer(to: &matrix.m) {
            $0.withMemoryRebound(to: GLfloat.self, capacity: 16) { glUniformMatrix4fv(transformLocation, 1, GLboolean(GL_FALSE), $0) }
        }
        glBindVertexArray(vertexArray)
        glDrawArrays(GLenum(GL_TRIANGLES), 0, 3)
        glBindVertexArray(0)
        #endif
    }

    // MARK: GL objects

    private static let vertexSource = """
        #version 300 es
        layout(location = 0) in vec2 position;
        layout(location = 2) in vec3 color;
        uniform mat4 transform;
        out vec3 shade;
        void main() {
            gl_Position = transform * vec4(position, 0.0, 1.0);
            shade = color;
        }
        """

    private static let fragmentSource = """
        #version 300 es
        precision mediump float;
        in vec3 shade;
        out vec4 fragColor;
        void main() { fragColor = vec4(shade, 1.0); }
        """

    private func setUpGL() {
        #if os(Android) || os(iOS)
        guard let vertex = compile(GLenum(GL_VERTEX_SHADER), Self.vertexSource),
              let fragment = compile(GLenum(GL_FRAGMENT_SHADER), Self.fragmentSource)
        else { return }
        let linked = glCreateProgram()
        glAttachShader(linked, vertex)
        glAttachShader(linked, fragment)
        glLinkProgram(linked)
        glDeleteShader(vertex)
        glDeleteShader(fragment)
        var status: GLint = 0
        glGetProgramiv(linked, GLenum(GL_LINK_STATUS), &status)
        guard status != 0 else { glDeleteProgram(linked); return }
        program = linked
        transformLocation = glGetUniformLocation(linked, "transform")

        // x, y, then r, g, b for each corner.
        let vertices: [GLfloat] = [
            0, 0.8, 1, 0.35, 0.3,
            -0.7, -0.45, 0.3, 0.85, 0.4,
            0.7, -0.45, 0.3, 0.45, 1,
        ]
        glGenVertexArrays(1, &vertexArray)
        glBindVertexArray(vertexArray)
        glGenBuffers(1, &vertexBuffer)
        glBindBuffer(GLenum(GL_ARRAY_BUFFER), vertexBuffer)
        vertices.withUnsafeBytes {
            glBufferData(GLenum(GL_ARRAY_BUFFER), GLsizeiptr($0.count), $0.baseAddress, GLenum(GL_STATIC_DRAW))
        }
        let stride = GLsizei(5 * MemoryLayout<GLfloat>.size)
        glEnableVertexAttribArray(GLuint(GLKVertexAttrib.position.rawValue))
        glVertexAttribPointer(GLuint(GLKVertexAttrib.position.rawValue), 2, GLenum(GL_FLOAT), GLboolean(GL_FALSE), stride, nil)
        glEnableVertexAttribArray(GLuint(GLKVertexAttrib.color.rawValue))
        glVertexAttribPointer(
            GLuint(GLKVertexAttrib.color.rawValue), 3, GLenum(GL_FLOAT), GLboolean(GL_FALSE), stride,
            UnsafeRawPointer(bitPattern: 2 * MemoryLayout<GLfloat>.size)
        )
        glBindVertexArray(0)
        #endif
    }

    #if os(Android) || os(iOS)
    private func compile(_ kind: GLenum, _ source: String) -> GLuint? {
        let shader = glCreateShader(kind)
        source.withCString { text in
            var pointer: UnsafePointer<GLchar>? = text
            glShaderSource(shader, 1, &pointer, nil)
        }
        glCompileShader(shader)
        var status: GLint = 0
        glGetShaderiv(shader, GLenum(GL_COMPILE_STATUS), &status)
        guard status != 0 else { glDeleteShader(shader); return nil }
        return shader
    }
    #endif
}
