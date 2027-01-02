import UIKit
import LanternKit

final class ShelfViewController: UIViewController {
    @IBOutlet weak var titleLabel: UILabel!

    override func viewDidLoad() {
        super.viewDidLoad()
        titleLabel.text = Palette.greeting
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}
