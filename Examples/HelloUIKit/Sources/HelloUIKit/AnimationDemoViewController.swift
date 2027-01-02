import UIKit

/// Animation: springs, keyframes, transitions, a property animator scrubbed by dragging, a shape layer's
/// stroke, gradients, a blur over moving content and a UIKit Dynamics playground, each in a card of a
/// scrolling list.
final class AnimationDemoViewController: UIViewController {
    private let scrollView = UIScrollView()
    private let stack = UIStackView()
    private var animator: UIViewPropertyAnimator?
    private var dynamics: UIDynamicAnimator?
    private var gravity: UIGravityBehavior?
    private var collision: UICollisionBehavior?
    private var bounce: UIDynamicItemBehavior?
    private let playground = PlaygroundView()
    private var dropped = 0
    private let fieldArea = PlaygroundView()
    private let fieldBall = BallView(frame: CGRect(x: 0, y: 0, width: 44, height: 44))
    private var fieldDynamics: UIDynamicAnimator?
    private var fieldDamping: UIDynamicItemBehavior?
    private var spring: UIFieldBehavior?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Animation"
        view.backgroundColor = .systemGroupedBackground

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)
        stack.axis = .vertical
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 16),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            stack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -16),
        ])

        stack.addArrangedSubview(springCard())
        stack.addArrangedSubview(keyframeCard())
        stack.addArrangedSubview(transitionCard())
        stack.addArrangedSubview(scrubCard())
        stack.addArrangedSubview(strokeCard())
        stack.addArrangedSubview(gradientCard())
        stack.addArrangedSubview(blurCard())
        stack.addArrangedSubview(dynamicsCard())
        stack.addArrangedSubview(fieldCard())
    }


    // MARK: Cards

    /// A titled card with an area of `height` for the demo and a row of buttons.
    private func card(_ title: String, _ detail: String, height: CGFloat, buttons: [(String, () -> Void)]) -> (UIView, UIView) {
        let card = UIView()
        card.backgroundColor = .secondarySystemGroupedBackground
        card.layer.cornerRadius = 16
        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = .boldSystemFont(ofSize: 18)
        let detailLabel = UILabel()
        detailLabel.text = detail
        detailLabel.font = .systemFont(ofSize: 14)
        detailLabel.textColor = .secondaryLabel
        detailLabel.numberOfLines = 0
        let area = UIView()
        area.clipsToBounds = true
        area.layer.cornerRadius = 10
        area.backgroundColor = .tertiarySystemGroupedBackground
        area.heightAnchor.constraint(equalToConstant: height).isActive = true
        let row = UIStackView(arrangedSubviews: buttons.map { makeButton($0.0, action: $0.1) })
        row.distribution = .fillEqually
        row.spacing = 8
        let content = UIStackView(arrangedSubviews: [titleLabel, detailLabel, area] + (buttons.isEmpty ? [] : [row]))
        content.axis = .vertical
        content.spacing = 8
        content.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(content)
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: card.topAnchor, constant: 14),
            content.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -14),
            content.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            content.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
        ])
        return (card, area)
    }

    private func makeButton(_ title: String, action: @escaping () -> Void) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        button.backgroundColor = .systemGray5
        button.layer.cornerRadius = 10
        button.heightAnchor.constraint(equalToConstant: 40).isActive = true
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return button
    }

    private func ball(_ color: UIColor, size: CGFloat = 44) -> UIView {
        let v = UIView(frame: CGRect(x: 0, y: 0, width: size, height: size))
        v.backgroundColor = color
        v.layer.cornerRadius = size / 2
        return v
    }

    private func springCard() -> UIView {
        let bouncy = ball(.systemPink), damped = ball(.systemBlue)
        var right = false
        let (card, area) = card("Springs", "A bouncy spring (duration and bounce) and a damped one (damping ratio).",
                                height: 120, buttons: [("Spring", {
            right.toggle()
            let width = bouncy.superview?.bounds.width ?? 300
            UIView.animate(springDuration: 0.6, bounce: 0.45) {
                bouncy.center.x = right ? width - 40 : 40
                bouncy.transform = right ? CGAffineTransform(scaleX: 1.3, y: 1.3) : .identity
            }
            UIView.animate(withDuration: 0.8, delay: 0, usingSpringWithDamping: 0.9, initialSpringVelocity: 0) {
                damped.center.x = right ? width - 40 : 40
            }
        })])
        bouncy.center = CGPoint(x: 40, y: 35)
        damped.center = CGPoint(x: 40, y: 85)
        area.addSubview(bouncy)
        area.addSubview(damped)
        return card
    }

    private func keyframeCard() -> UIView {
        let square = UIView(frame: CGRect(x: 16, y: 16, width: 40, height: 40))
        square.backgroundColor = .systemOrange
        square.layer.cornerRadius = 8
        let (card, area) = card("Keyframes", "Around the box in four keyframes, turning and changing color, cubic mode.",
                                height: 140, buttons: [("Run", {
            guard let area = square.superview else { return }
            let w = area.bounds.width, h = area.bounds.height
            UIView.animateKeyframes(withDuration: 2, delay: 0, options: [.calculationModeCubic]) {
                UIView.addKeyframe(withRelativeStartTime: 0, relativeDuration: 0.25) {
                    square.center = CGPoint(x: w - 36, y: 36)
                    square.transform = CGAffineTransform(rotationAngle: .pi / 2)
                    square.backgroundColor = .systemGreen
                }
                UIView.addKeyframe(withRelativeStartTime: 0.25, relativeDuration: 0.25) {
                    square.center = CGPoint(x: w - 36, y: h - 36)
                    square.transform = CGAffineTransform(rotationAngle: .pi)
                    square.backgroundColor = .systemTeal
                }
                UIView.addKeyframe(withRelativeStartTime: 0.5, relativeDuration: 0.25) {
                    square.center = CGPoint(x: 36, y: h - 36)
                    square.transform = CGAffineTransform(rotationAngle: .pi * 1.5)
                    square.backgroundColor = .systemPurple
                }
                UIView.addKeyframe(withRelativeStartTime: 0.75, relativeDuration: 0.25) {
                    square.center = CGPoint(x: 36, y: 36)
                    square.transform = .identity
                    square.backgroundColor = .systemOrange
                }
            }
        })])
        area.addSubview(square)
        return card
    }

    private func transitionCard() -> UIView {
        let face = UILabel()
        face.text = "Front"
        face.textAlignment = .center
        face.font = .boldSystemFont(ofSize: 28)
        face.textColor = .white
        face.backgroundColor = .systemIndigo
        face.layer.cornerRadius = 12
        face.clipsToBounds = true
        var front = true
        func flip(_ options: UIView.AnimationOptions) {
            guard let container = face.superview else { return }
            front.toggle()
            UIView.transition(with: container, duration: 0.6, options: options, animations: {
                face.text = front ? "Front" : "Back"
                face.backgroundColor = front ? .systemIndigo : .systemRed
            })
        }
        let (card, area) = card("Transitions", "transition(with:) flips, curls (as a flip) and cross-dissolves.",
                                height: 130, buttons: [
                                    ("Flip", { flip(.transitionFlipFromLeft) }),
                                    ("Curl", { flip(.transitionCurlUp) }),
                                    ("Dissolve", { flip(.transitionCrossDissolve) }),
                                ])
        face.translatesAutoresizingMaskIntoConstraints = false
        area.addSubview(face)
        NSLayoutConstraint.activate([
            face.centerXAnchor.constraint(equalTo: area.centerXAnchor),
            face.centerYAnchor.constraint(equalTo: area.centerYAnchor),
            face.widthAnchor.constraint(equalToConstant: 160),
            face.heightAnchor.constraint(equalToConstant: 100),
        ])
        return card
    }

    private func scrubCard() -> UIView {
        let box = UIView(frame: CGRect(x: 16, y: 30, width: 60, height: 60))
        box.backgroundColor = .systemGreen
        box.layer.cornerRadius = 12
        let (card, area) = card("Property animator", "Drag across to scrub; let go to finish (or reverse if under half way).",
                                height: 120, buttons: [("Reset", { [weak self] in self?.resetAnimator(box) })])
        area.addSubview(box)
        let pan: UIPanGestureRecognizer
        #if os(Android)
        pan = UIPanGestureRecognizer { [weak self] in self?.scrub($0 as! UIPanGestureRecognizer, box: box) }
        #else
        pan = UIPanGestureRecognizer()
        #endif
        area.addGestureRecognizer(pan)
        scrollView.panGestureRecognizer.require(toFail: pan)
        return card
    }

    private func makeAnimator(_ box: UIView) -> UIViewPropertyAnimator {
        let width = box.superview?.bounds.width ?? 300
        return UIViewPropertyAnimator(duration: 1, curve: .easeInOut) {
            box.center.x = width - 46
            box.transform = CGAffineTransform(rotationAngle: .pi)
            box.backgroundColor = .systemPurple
            box.layer.cornerRadius = 30
        }
    }

    private func scrub(_ pan: UIPanGestureRecognizer, box: UIView) {
        guard let area = box.superview else { return }
        switch pan.state {
        case .began:
            if animator == nil || animator?.state == .inactive {
                animator = makeAnimator(box)
                animator?.pausesOnCompletion = true
            }
            animator?.pauseAnimation()
        case .changed:
            let x = pan.location(in: area).x
            animator?.fractionComplete = min(max((x - 46) / max(area.bounds.width - 92, 1), 0), 1)
        case .ended, .cancelled:
            guard let animator else { return }
            animator.isReversed = animator.fractionComplete < 0.5
            animator.continueAnimation(withTimingParameters: UISpringTimingParameters(dampingRatio: 0.7), durationFactor: 0.6)
        default:
            break
        }
    }

    private func resetAnimator(_ box: UIView) {
        if let animator, animator.state == .active {
            animator.stopAnimation(false)
            animator.finishAnimation(at: .start)
        }
        animator = nil
        UIView.performWithoutAnimation {
            box.transform = .identity
            box.center.x = 46
            box.backgroundColor = .systemGreen
            box.layer.cornerRadius = 12
        }
    }

    private func strokeCard() -> UIView {
        let shape = CAShapeLayer()
        let path = UIBezierPath(roundedRect: CGRect(x: 0, y: 0, width: 100, height: 100), cornerRadius: 30)
        shape.path = path.cgPath
        shape.fillColor = nil
        shape.strokeColor = UIColor.systemBlue.cgColor
        shape.lineWidth = 8
        shape.lineCap = .round
        shape.frame = CGRect(x: 0, y: 0, width: 100, height: 100)
        let ring = CAShapeLayer()
        ring.path = UIBezierPath(ovalIn: CGRect(x: 0, y: 0, width: 100, height: 100)).cgPath
        ring.fillColor = nil
        ring.strokeColor = UIColor.systemPink.cgColor
        ring.lineWidth = 6
        ring.lineCap = .round
        ring.strokeEnd = 0.25
        ring.frame = CGRect(x: 0, y: 0, width: 100, height: 100)
        let (card, area) = card("Shape layer", "strokeEnd drawn in, and a spinner from strokeStart and a rotation.",
                                height: 130, buttons: [("Draw", {
            let draw = CABasicAnimation(keyPath: "strokeEnd")
            draw.fromValue = 0
            draw.toValue = 1
            draw.duration = 1.2
            draw.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            shape.add(draw, forKey: "draw")
        })])
        let holder = UIView(frame: CGRect(x: 0, y: 15, width: 100, height: 100))
        holder.layer.addSublayer(shape)
        let spinner = UIView(frame: CGRect(x: 0, y: 15, width: 100, height: 100))
        spinner.layer.addSublayer(ring)
        area.addSubview(holder)
        area.addSubview(spinner)
        holder.center.x = 90
        spinner.autoresizingMask = [.flexibleLeftMargin]
        DispatchQueue.main.async {
            spinner.center.x = max(area.bounds.width - 90, 200)
            let spin = CABasicAnimation(keyPath: "transform.rotation.z")
            spin.fromValue = 0
            spin.toValue = CGFloat.pi * 2
            spin.duration = 1
            spin.repeatCount = .infinity
            ring.add(spin, forKey: "spin")
            let grow = CABasicAnimation(keyPath: "strokeEnd")
            grow.fromValue = 0.1
            grow.toValue = 0.8
            grow.duration = 0.9
            grow.autoreverses = true
            grow.repeatCount = .infinity
            ring.add(grow, forKey: "grow")
        }
        return card
    }

    private func gradientCard() -> UIView {
        let (card, area) = card("Gradients", "Axial with animated colors, radial and conic CAGradientLayers.", height: 110, buttons: [])
        let row = UIStackView()
        row.distribution = .fillEqually
        row.spacing = 10
        row.translatesAutoresizingMaskIntoConstraints = false
        area.addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: area.topAnchor, constant: 10),
            row.bottomAnchor.constraint(equalTo: area.bottomAnchor, constant: -10),
            row.leadingAnchor.constraint(equalTo: area.leadingAnchor, constant: 10),
            row.trailingAnchor.constraint(equalTo: area.trailingAnchor, constant: -10),
        ])
        for type in [CAGradientLayerType.axial, .radial, .conic] {
            let v = GradientView()
            v.layer.cornerRadius = 10
            v.clipsToBounds = true
            let g = v.layer as! CAGradientLayer
            g.type = type
            switch type {
            case .axial:
                g.colors = [UIColor.systemPink.cgColor, UIColor.systemOrange.cgColor]
                g.startPoint = CGPoint(x: 0, y: 0)
                g.endPoint = CGPoint(x: 1, y: 1)
                let shift = CABasicAnimation(keyPath: "colors")
                shift.toValue = [UIColor.systemBlue.cgColor, UIColor.systemGreen.cgColor]
                shift.duration = 2
                shift.autoreverses = true
                shift.repeatCount = .infinity
                g.add(shift, forKey: "shift")
            case .radial:
                g.colors = [UIColor.white.cgColor, UIColor.systemIndigo.cgColor]
                g.startPoint = CGPoint(x: 0.5, y: 0.5)
                g.endPoint = CGPoint(x: 1, y: 1)
            default:
                g.colors = [UIColor.systemRed, .systemYellow, .systemGreen, .systemBlue, .systemPurple, .systemRed].map(\.cgColor)
                g.startPoint = CGPoint(x: 0.5, y: 0.5)
                g.endPoint = CGPoint(x: 0.5, y: 0)
            }
            row.addArrangedSubview(v)
        }
        return card
    }

    private func blurCard() -> UIView {
        let effects: [() -> UIVisualEffect] = [
            { UIBlurEffect(style: .systemMaterial) }, { UIBlurEffect(style: .systemThinMaterial) },
            { UIBlurEffect(style: .dark) }, { UIGlassEffect() },
        ]
        var index = 0
        let effectView = UIVisualEffectView(effect: effects[0]())
        let (card, area) = card("Blur", "A UIVisualEffectView over moving shapes, then glass; the effect change animates, "
                                    + "and the effect takes the view's corner radius.",
                                height: 160, buttons: [("Change", {
            index = (index + 1) % (effects.count + 1)
            UIView.animate(withDuration: 0.5) {
                effectView.effect = index < effects.count ? effects[index]() : nil
            }
        })])
        let colors: [UIColor] = [.systemPink, .systemYellow, .systemTeal, .systemPurple]
        for (i, color) in colors.enumerated() {
            let b = ball(color, size: 56)
            b.center = CGPoint(x: 40 + CGFloat(i) * 70, y: 40 + CGFloat(i % 2) * 70)
            area.addSubview(b)
            UIView.animate(withDuration: 1.6 + Double(i) * 0.3, delay: 0, options: [.repeat, .autoreverse, .curveEaseInOut]) {
                b.center.x += 120
                b.center.y += i % 2 == 0 ? 60 : -60
            }
        }
        let label = UILabel()
        label.text = "Frosted"
        label.font = .boldSystemFont(ofSize: 24)
        label.textAlignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        effectView.contentView.addSubview(label)
        // No clipsToBounds: the blur, its tint and glass's rim take the corner radius themselves, as on iOS.
        effectView.layer.cornerRadius = 16
        effectView.translatesAutoresizingMaskIntoConstraints = false
        area.addSubview(effectView)
        NSLayoutConstraint.activate([
            effectView.centerXAnchor.constraint(equalTo: area.centerXAnchor),
            effectView.centerYAnchor.constraint(equalTo: area.centerYAnchor),
            effectView.widthAnchor.constraint(equalTo: area.widthAnchor, multiplier: 0.6),
            effectView.heightAnchor.constraint(equalToConstant: 100),
            label.centerXAnchor.constraint(equalTo: effectView.contentView.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: effectView.contentView.centerYAnchor),
        ])
        return card
    }

    private func dynamicsCard() -> UIView {
        let (card, area) = card("Dynamics", "Gravity and collisions: drop boxes and balls, then push them all up.",
                                height: 260, buttons: [
                                    ("Drop", { [weak self] in self?.drop() }),
                                    ("Push", { [weak self] in self?.pushAll() }),
                                ])
        playground.translatesAutoresizingMaskIntoConstraints = false
        // The playground is laid out after this controller's view (it's deep in the scroll view), so start
        // once it has a size rather than in viewDidLayoutSubviews.
        playground.onLayout = { [weak self] in
            guard let self, self.dynamics == nil, self.playground.bounds.width > 0 else { return }
            self.startDynamics()
        }
        area.addSubview(playground)
        NSLayoutConstraint.activate([
            playground.topAnchor.constraint(equalTo: area.topAnchor),
            playground.bottomAnchor.constraint(equalTo: area.bottomAnchor),
            playground.leadingAnchor.constraint(equalTo: area.leadingAnchor),
            playground.trailingAnchor.constraint(equalTo: area.trailingAnchor),
        ])
        return card
    }

    private func fieldCard() -> UIView {
        let (card, area) = card("Spring field", "A field pulls the ball back to the middle: drag it or fling it, and it settles.",
                                height: 200, buttons: [
                                    ("Fling", { [weak self] in self?.fling() }),
                                ])
        fieldArea.translatesAutoresizingMaskIntoConstraints = false
        fieldArea.onLayout = { [weak self] in
            guard let self, self.fieldDynamics == nil, self.fieldArea.bounds.width > 0 else { return }
            self.startField()
        }
        fieldBall.backgroundColor = .systemIndigo
        fieldBall.layer.cornerRadius = 22
        fieldBall.addGestureRecognizer(UIPanGestureRecognizer { [weak self] g in self?.dragBall(g as! UIPanGestureRecognizer) })
        fieldArea.addSubview(fieldBall)
        area.addSubview(fieldArea)
        NSLayoutConstraint.activate([
            fieldArea.topAnchor.constraint(equalTo: area.topAnchor),
            fieldArea.bottomAnchor.constraint(equalTo: area.bottomAnchor),
            fieldArea.leadingAnchor.constraint(equalTo: area.leadingAnchor),
            fieldArea.trailingAnchor.constraint(equalTo: area.trailingAnchor),
        ])
        return card
    }

    // MARK: Dynamics

    private func startField() {
        let animator = UIDynamicAnimator(referenceView: fieldArea)
        let middle = CGPoint(x: fieldArea.bounds.midX, y: fieldArea.bounds.midY)
        fieldBall.center = CGPoint(x: 40, y: 40)
        let spring = UIFieldBehavior.springField()
        spring.position = middle
        spring.strength = 2.56
        spring.addItem(fieldBall)
        let damping = UIDynamicItemBehavior(items: [fieldBall])
        damping.density = 0.1
        damping.resistance = 12.8
        damping.allowsRotation = false
        animator.addBehavior(damping)
        animator.addBehavior(spring)
        fieldDynamics = animator
        fieldDamping = damping
        self.spring = spring
    }

    private func dragBall(_ pan: UIPanGestureRecognizer) {
        guard let fieldDynamics, let spring, let fieldDamping else { return }
        switch pan.state {
        case .began:
            fieldDynamics.removeBehavior(spring)
        case .changed:
            let t = pan.translation(in: fieldArea)
            fieldBall.center = CGPoint(x: fieldBall.center.x + t.x, y: fieldBall.center.y + t.y)
            pan.setTranslation(.zero, in: fieldArea)
            fieldDynamics.updateItem(usingCurrentState: fieldBall)
        default:
            let v = fieldDamping.linearVelocity(for: fieldBall), fling = pan.velocity(in: fieldArea)
            fieldDamping.addLinearVelocity(CGPoint(x: fling.x - v.x, y: fling.y - v.y), for: fieldBall)
            fieldDynamics.addBehavior(spring)
        }
    }

    private func fling() {
        fieldDamping?.addLinearVelocity(CGPoint(x: 1400, y: -900), for: fieldBall)
    }

    private func startDynamics() {
        let animator = UIDynamicAnimator(referenceView: playground)
        let gravity = UIGravityBehavior(items: [])
        let collision = UICollisionBehavior(items: [])
        collision.translatesReferenceBoundsIntoBoundary = true
        let bounce = UIDynamicItemBehavior(items: [])
        bounce.elasticity = 0.5
        bounce.friction = 0.3
        animator.addBehavior(gravity)
        animator.addBehavior(collision)
        animator.addBehavior(bounce)
        dynamics = animator
        self.gravity = gravity
        self.collision = collision
        self.bounce = bounce
        for _ in 0..<4 { drop() }
    }

    private func drop() {
        guard let gravity, let collision, let bounce, let dynamics, playground.bounds.width > 0 else { return }
        dropped += 1
        let colors: [UIColor] = [.systemRed, .systemOrange, .systemGreen, .systemBlue, .systemPurple, .systemTeal]
        let size = CGFloat([36, 44, 52][dropped % 3])
        let item: UIView = dropped % 2 == 0 ? BallView(frame: CGRect(x: 0, y: 0, width: size, height: size)) : UIView(frame: CGRect(x: 0, y: 0, width: size, height: size))
        item.backgroundColor = colors[dropped % colors.count]
        item.layer.cornerRadius = dropped % 2 == 0 ? size / 2 : 6
        let x = 30 + CGFloat((dropped * 53) % max(Int(playground.bounds.width) - 60, 1))
        item.center = CGPoint(x: x, y: 30)
        item.transform = CGAffineTransform(rotationAngle: CGFloat(dropped) * 0.4)
        playground.addSubview(item)
        // Keep a dozen at most.
        let items = playground.subviews
        if items.count > 12, let oldest = items.first {
            gravity.removeItem(oldest)
            collision.removeItem(oldest)
            bounce.removeItem(oldest)
            oldest.removeFromSuperview()
        }
        gravity.addItem(item)
        collision.addItem(item)
        bounce.addItem(item)
        dynamics.updateItem(usingCurrentState: item)
    }

    private func pushAll() {
        guard let dynamics else { return }
        let push = UIPushBehavior(items: playground.subviews, mode: .instantaneous)
        push.pushDirection = CGVector(dx: 0.05, dy: -0.6)
        dynamics.addBehavior(push)
        push.action = { [weak dynamics, weak push] in
            if let push, !push.active { dynamics?.removeBehavior(push) }
        }
    }
}

/// A view whose layer is a gradient.
private final class GradientView: UIView {
    override class var layerClass: AnyClass { CAGradientLayer.self }
}

/// The dynamics playground: tells the demo when it has been laid out.
private final class PlaygroundView: UIView {
    var onLayout: (() -> Void)?
    override func layoutSubviews() {
        super.layoutSubviews()
        onLayout?()
    }
}

/// A round item for dynamics: collides as a circle.
private final class BallView: UIView {
    override var collisionBoundsType: UIDynamicItemCollisionBoundsType { .ellipse }
}
