import GLKit
import UIKit

/// A wireframe cube: its rotation is a quaternion from the sliders, slerped toward a target when "Ease" is on, and
/// each corner goes through GLKit's model, view and projection matrices and GLKMathProject onto the view.
final class GlSpotlightCubeViewController: UIViewController {
    private let canvas = GlSpotlightCubeView()
    private let yaw = UISlider()
    private let pitch = UISlider()
    private let readout = UILabel()
    private let ease = UISwitch()
    private var timer: DispatchSourceTimer?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        canvas.backgroundColor = .secondarySystemBackground
        canvas.layer.cornerRadius = 12
        readout.numberOfLines = 0
        readout.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        for slider in [yaw, pitch] {
            slider.minimumValue = -180
            slider.maximumValue = 180
            slider.addAction(UIAction { [weak self] _ in self?.update() }, for: .valueChanged)
        }
        yaw.value = 30
        pitch.value = -20
        ease.addAction(UIAction { [weak self] _ in self?.toggleEasing() }, for: .valueChanged)

        let easeRow = UIStackView(arrangedSubviews: [label("Spin with slerp"), ease])
        easeRow.spacing = 8
        let stack = UIStackView(arrangedSubviews: [
            canvas, label("Yaw (degrees)"), yaw, label("Pitch (degrees)"), pitch, easeRow, readout,
        ])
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
        update()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // The projected corner needs the canvas's size, which it only has once laid out.
        if canvas.bounds.size != laidOutSize {
            laidOutSize = canvas.bounds.size
            update()
        }
    }
    private var laidOutSize = CGSize.zero

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        timer?.cancel()
        timer = nil
        ease.isOn = false
    }

    private func label(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = .preferredFont(forTextStyle: .subheadline)
        return label
    }

    private var rotation: GLKQuaternion {
        let yawTurn = GLKQuaternionMakeWithAngleAndAxis(GLKMathDegreesToRadians(yaw.value), 0, 1, 0)
        let pitchTurn = GLKQuaternionMakeWithAngleAndAxis(GLKMathDegreesToRadians(pitch.value), 1, 0, 0)
        return GLKQuaternionMultiply(pitchTurn, yawTurn)
    }

    /// Eases the sliders a step at a time toward the opposite corner, with slerp between the two rotations.
    private func toggleEasing() {
        timer?.cancel()
        timer = nil
        guard ease.isOn else { return }
        let start = rotation
        let end = GLKQuaternionMultiply(
            GLKQuaternionMakeWithAngleAndAxis(GLKMathDegreesToRadians(170), 0, 1, 0), start
        )
        var t: Float = 0
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now(), repeating: .milliseconds(33))
        timer.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                t += 0.01
                if t > 1 { t = 0 }
                self.render(GLKQuaternionSlerp(start, end, t), note: String(format: "slerp t = %.2f", t))
            }
        }
        timer.resume()
        self.timer = timer
    }

    private func update() {
        guard !ease.isOn else { return }
        render(rotation, note: "from the sliders")
    }

    private func render(_ quaternion: GLKQuaternion, note: String) {
        let model = GLKMatrix4MakeWithQuaternion(quaternion)
        canvas.model = model
        let corner = GLKMatrix4MultiplyVector3(model, GLKVector3Make(1, 1, 1))
        readout.text = """
        Rotation (\(note)): \(String(format: "%.1f", GLKMathRadiansToDegrees(GLKQuaternionAngle(quaternion))))°
        about \(NSStringFromGLKVector3(GLKQuaternionAxis(quaternion)))
        Corner (1, 1, 1) moves to \(NSStringFromGLKVector3(corner))
        On screen at \(canvas.projectedCorner.map(NSStringFromGLKVector3) ?? "-")
        """
    }
}

/// Draws a unit cube's edges through a model matrix, a look-at view and a perspective projection.
final class GlSpotlightCubeView: UIView {
    var model = GLKMatrix4Identity { didSet { setNeedsDisplay() } }

    /// Where the corner (1, 1, 1) is drawn, in GLKit's window coordinates; nil before the view has a size.
    var projectedCorner: GLKVector3? {
        guard bounds.width > 0, bounds.height > 0 else { return nil }
        var viewport = viewport
        return GLKMathProject(Self.corners[6], modelView, projection, &viewport)
    }

    private var modelView: GLKMatrix4 { GLKMatrix4Multiply(GLKMatrix4MakeLookAt(0, 0, 6, 0, 0, 0, 0, 1, 0), model) }
    private var projection: GLKMatrix4 {
        GLKMatrix4MakePerspective(GLKMathDegreesToRadians(45), Float(bounds.width / max(bounds.height, 1)), 0.1, 100)
    }
    private var viewport: [Int32] { [0, 0, Int32(bounds.width), Int32(bounds.height)] }

    private static let corners: [GLKVector3] = [
        (-1, -1, -1), (1, -1, -1), (1, 1, -1), (-1, 1, -1), (-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1),
    ].map { GLKVector3Make($0.0, $0.1, $0.2) }
    private static let edges = [
        (0, 1), (1, 2), (2, 3), (3, 0), (4, 5), (5, 6), (6, 7), (7, 4), (0, 4), (1, 5), (2, 6), (3, 7),
    ]

    override func draw(_ rect: CGRect) {
        let modelView = modelView, projection = projection
        var viewport = viewport
        // GLKit's window coordinates grow upward; UIKit's grow downward.
        let points = Self.corners.map { corner -> CGPoint in
            let window = GLKMathProject(corner, modelView, projection, &viewport)
            return CGPoint(x: CGFloat(window.x), y: bounds.height - CGFloat(window.y))
        }
        let path = UIBezierPath()
        for (a, b) in Self.edges {
            path.move(to: points[a])
            path.addLine(to: points[b])
        }
        path.lineWidth = 2
        UIColor.systemBlue.setStroke()
        path.stroke()
        UIColor.systemOrange.setFill()
        UIBezierPath(ovalIn: CGRect(x: points[6].x - 5, y: points[6].y - 5, width: 10, height: 10)).fill()
    }
}

/// A sun, a planet and its moon placed by a GLKMatrixStack: the planet's transform is pushed on the sun's, the
/// moon's on the planet's, and popped back for the next body.
final class GlSpotlightOrreryViewController: UIViewController {
    private let canvas = GlSpotlightOrreryView()
    private let speed = UISlider()
    private let readout = UILabel()
    private var timer: DispatchSourceTimer?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        canvas.backgroundColor = .black
        canvas.layer.cornerRadius = 12
        speed.minimumValue = 0
        speed.maximumValue = 4
        speed.value = 1
        readout.numberOfLines = 0
        readout.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        let caption = UILabel()
        caption.text = "Speed"
        let stack = UIStackView(arrangedSubviews: [canvas, caption, speed, readout])
        stack.axis = .vertical
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor),
            canvas.heightAnchor.constraint(equalToConstant: 300),
        ])
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now(), repeating: .milliseconds(33))
        timer.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.tick() } }
        timer.resume()
        self.timer = timer
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        timer?.cancel()
        timer = nil
    }

    private func tick() {
        canvas.time += speed.value / 30
        canvas.setNeedsDisplay()
        let bodies = canvas.bodies
        readout.text = bodies.map { "\($0.name): \(NSStringFromGLKVector3($0.position))" }.joined(separator: "\n")
            + "\nStack depth while placing the moon: \(canvas.deepest)"
    }
}

final class GlSpotlightOrreryView: UIView {
    var time: Float = 0
    private(set) var bodies: [(name: String, position: GLKVector3, radius: CGFloat, color: UIColor)] = []
    private(set) var deepest: Int32 = 0

    /// Places the bodies: each transform builds on the one below it on the stack.
    private func place() {
        let stack = GLKMatrixStackCreate(kCFAllocatorDefault)!.takeRetainedValue()
        var placed: [(String, GLKVector3, CGFloat, UIColor)] = []
        func record(_ name: String, _ radius: CGFloat, _ color: UIColor) {
            let position = GLKMatrix4MultiplyVector3WithTranslation(
                GLKMatrixStackGetMatrix4(stack), GLKVector3Make(0, 0, 0)
            )
            placed.append((name, position, radius, color))
        }
        GLKMatrixStackRotateZ(stack, time * 0.1)
        record("Sun", 22, .systemYellow)
        GLKMatrixStackPush(stack)
        GLKMatrixStackRotateZ(stack, time)
        GLKMatrixStackTranslate(stack, 100, 0, 0)
        record("Planet", 10, .systemBlue)
        GLKMatrixStackPush(stack)
        GLKMatrixStackRotateZ(stack, time * 4)
        GLKMatrixStackTranslate(stack, 26, 0, 0)
        deepest = GLKMatrixStackSize(stack)
        record("Moon", 4, .lightGray)
        GLKMatrixStackPop(stack)
        GLKMatrixStackPop(stack)
        GLKMatrixStackPush(stack)
        GLKMatrixStackRotateZ(stack, -time * 0.6)
        GLKMatrixStackTranslate(stack, 0, 135, 0)
        record("Outer planet", 7, .systemRed)
        GLKMatrixStackPop(stack)
        bodies = placed.map { (name: $0.0, position: $0.1, radius: $0.2, color: $0.3) }
    }

    override func draw(_ rect: CGRect) {
        place()
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        for body in bodies {
            let x = center.x + CGFloat(body.position.x), y = center.y - CGFloat(body.position.y)
            body.color.setFill()
            UIBezierPath(ovalIn: CGRect(x: x - body.radius, y: y - body.radius, width: body.radius * 2,
                                        height: body.radius * 2)).fill()
        }
    }
}
