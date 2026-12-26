import Symbols
import UIKit

/// Plays symbol effects on an image view, with the options and modifiers picked on screen.
final class Small3SymbolsDemoViewController: Small3StackViewController {
    private let imageView = UIImageView(image: UIImage(systemName: "heart.fill"))
    private let effects = UISegmentedControl(items: ["Bounce", "Pulse", "Wiggle", "Rotate", "Scale", "Breathe"])
    private let direction = UISegmentedControl(items: ["Default", "Up", "Down"])
    private var repeats: UISwitch!
    private var fast: UISwitch!
    private var status: UILabel!

    override func viewDidLoad() {
        super.viewDidLoad()
        imageView.contentMode = .scaleAspectFit
        imageView.tintColor = .systemPink
        imageView.heightAnchor.constraint(equalToConstant: 96).isActive = true
        stack.addArrangedSubview(imageView)
        effects.selectedSegmentIndex = 0
        direction.selectedSegmentIndex = 0
        stack.addArrangedSubview(effects)
        stack.addArrangedSubview(direction)
        repeats = addSwitch("Repeat 3 times")
        fast = addSwitch("Twice as fast")
        addButton("Play") { [weak self] in self?.play() }
        addButton("Remove all effects") { [weak self] in
            self?.imageView.removeAllSymbolEffects()
            self?.status.text = "Removed."
        }
        status = addLabel("Pick an effect and play it.", style: .callout)

        addLabel("Effects are values", style: .headline)
        let bounce: BounceSymbolEffect = .bounce
        addLabel("""
            .bounce.up == .bounce.up: \(bounce.up == BounceSymbolEffect.bounce.up)
            .bounce.up == .bounce.down: \(bounce.up == bounce.down)
            .replace.downUp == ReplaceSymbolEffect.downUp: \(ReplaceSymbolEffect.replace.downUp == ReplaceSymbolEffect.downUp)
            .repeat(2).speed(2) == .speed(2).repeat(2): \(SymbolEffectOptions.repeat(2).speed(2) == SymbolEffectOptions.speed(2).repeat(2))
            .nonRepeating == .default: \(SymbolEffectOptions.nonRepeating == SymbolEffectOptions.default)
            """, style: .callout)
    }

    private func play() {
        var options = SymbolEffectOptions.default
        if repeats.isOn { options = options.repeat(.periodic(3, delay: 0.2)) }
        if fast.isOn { options = options.speed(2) }
        let up = direction.selectedSegmentIndex == 1, down = direction.selectedSegmentIndex == 2
        let done: UISymbolEffectCompletion = { [weak self] context in
            self?.status.text = context.isFinished ? "Finished." : "Stopped before the end."
        }
        imageView.removeAllSymbolEffects(animated: false)
        switch effects.selectedSegmentIndex {
        case 0:
            let effect: BounceSymbolEffect = up ? BounceSymbolEffect.bounce.up : down ? BounceSymbolEffect.bounce.down : .bounce
            imageView.addSymbolEffect(effect, options: options, completion: done)
        case 1:
            imageView.addSymbolEffect(.pulse, options: options, completion: done)
        case 2:
            let effect: WiggleSymbolEffect = up ? WiggleSymbolEffect.wiggle.up : down ? WiggleSymbolEffect.wiggle.down : .wiggle
            imageView.addSymbolEffect(effect, options: options, completion: done)
        case 3:
            let effect: RotateSymbolEffect = down ? RotateSymbolEffect.rotate.counterClockwise : RotateSymbolEffect.rotate.clockwise
            imageView.addSymbolEffect(effect, options: options, completion: done)
        case 4:
            let effect: ScaleSymbolEffect = down ? ScaleSymbolEffect.scale.down : ScaleSymbolEffect.scale.up
            imageView.addSymbolEffect(effect, options: options, completion: done)
        default:
            imageView.addSymbolEffect(.breathe, options: options, completion: done)
        }
        status.text = "Playing \(effects.titleForSegment(at: effects.selectedSegmentIndex) ?? "")…"
    }
}
