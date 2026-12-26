import UIKit

/// Hears when the add-passes controller is done.
public protocol PKAddPassesViewControllerDelegate: AnyObject {
    /// The user is back from the wallet app (or it couldn't open). Dismiss the controller here.
    func addPassesViewControllerDidFinish(_ controller: PKAddPassesViewController)
}

extension PKAddPassesViewControllerDelegate {
    /// Without the method, the controller dismisses itself.
    public func addPassesViewControllerDidFinish(_ controller: PKAddPassesViewController) {
        MainActor.assumeIsolated { controller.dismiss(animated: true) }
    }
}

/// Shows passes for the user to add, in the wallet app: like the other controllers that hand off to another app,
/// it stands transparent over the presenter, opens the passes in the wallet app (the one that opens
/// `application/vnd.apple.pkpass` files) as it appears, and tells its delegate once the user is back. The
/// initializers return nil when there's no platform to open other apps or a pass isn't valid.
@preconcurrency @MainActor open class PKAddPassesViewController: UIViewController {
    /// Whether passes can be handed to a wallet app.
    open class func canAddPasses() -> Bool { PKPassLibrary.isPassLibraryAvailable() }

    open weak var delegate: (any PKAddPassesViewControllerDelegate)?

    let _passes: [PKPass]
    private var _started = false
    private var _finished = false
    private var _left = false
    private var _observers: [NSObjectProtocol] = []

    public convenience init?(pass: PKPass) {
        self.init(passes: [pass])
    }

    public init?(passes: [PKPass]) {
        guard !passes.isEmpty, Self.canAddPasses() else { return nil }
        _passes = passes
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .overFullScreen
        modalTransitionStyle = .crossDissolve
    }

    /// The `.pkpass` files' data.
    public convenience init?(passesData: [Data]) {
        guard let passes = try? passesData.map(PKPass.init(data:)) else { return nil }
        self.init(passes: passes)
    }

    /// A `.pkpasses` file: a zip archive of `.pkpass` files.
    public convenience init?(passesArchiveData: Data) {
        guard let passes = PKPass._passes(inArchive: passesArchiveData) else { return nil }
        self.init(passes: passes)
    }

    public convenience init?(passesArchiveAt passesArchiveFileURL: URL) {
        guard let data = try? Data(contentsOf: passesArchiveFileURL) else { return nil }
        self.init(passesArchiveData: data)
    }

    @available(*, deprecated, renamed: "init(passesArchiveAt:)")
    public convenience init?(passesArchiveAtFileURL passesArchiveFileURL: URL) {
        self.init(passesArchiveAt: passesArchiveFileURL)
    }

    @available(Android, unavailable, message: "Not available on Android: issuer-signed pass provisioning is Apple Wallet's")
    public init(issuerData: Data, signature: Data) throws {
        throw PKPassKitError(.notEntitledError)
    }

    public required init?(coder: NSCoder) {
        _passes = []
        super.init(coder: coder)
    }

    open override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor.black.withAlphaComponent(0.2)
    }

    open override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !_started else { return }
        _started = true
        let center = NotificationCenter.default
        _observers.append(center.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: nil) { [weak self] _ in
            MainActor.assumeIsolated { self?._left = true }
        })
        _observers.append(center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: nil) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self._left else { return }
                self._finish()
            }
        })
        if _PassPlatform.open(_passes.map(\._archive)) == .didCancelAddPasses { _finish() }
    }

    private func _finish() {
        guard !_finished else { return }
        _finished = true
        for observer in _observers { NotificationCenter.default.removeObserver(observer) }
        _observers = []
        if let delegate {
            delegate.addPassesViewControllerDidFinish(self)
        } else if presentingViewController != nil {
            dismiss(animated: true)
        }
    }
}

/// The add-to-wallet button's colors.
public enum PKAddPassButtonStyle: Int, Sendable {
    case black = 0
    case blackOutline = 1
}

/// A button that adds a pass to the wallet. It has no wallet's artwork: it says "Add to Wallet" in its style's
/// colors, with rounded corners. Give it an action that presents a `PKAddPassesViewController`.
@preconcurrency @MainActor open class PKAddPassButton: UIButton {
    open var addPassButtonStyle: PKAddPassButtonStyle {
        didSet { _applyStyle() }
    }

    public init(addPassButtonStyle style: PKAddPassButtonStyle) {
        addPassButtonStyle = style
        super.init(frame: .zero)
        _setUp()
    }

    public required init?(coder: NSCoder) {
        addPassButtonStyle = .black
        super.init(coder: coder)
        _setUp()
    }

    private func _setUp() {
        setTitle("Add to Wallet", for: .normal)
        titleLabel?.font = UIFont.systemFont(ofSize: 17, weight: .semibold)
        accessibilityLabel = "Add to Wallet"
        layer.cornerRadius = 8
        clipsToBounds = true
        _applyStyle()
    }

    private func _applyStyle() {
        backgroundColor = UIColor.black
        setTitleColor(.white, for: .normal)
        setTitleColor(UIColor.white.withAlphaComponent(0.5), for: .highlighted)
        layer.borderWidth = addPassButtonStyle == .blackOutline ? 1 : 0
        layer.borderColor = UIColor.white.withAlphaComponent(0.6).cgColor
    }

    /// At least 140 by 44 points.
    open override var intrinsicContentSize: CGSize {
        let size = super.intrinsicContentSize
        return CGSize(width: max(size.width + 32, 140), height: max(size.height, 44))
    }
}
