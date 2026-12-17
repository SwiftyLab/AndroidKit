import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import FoundationNetworking
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

/// A live mirror of another view (its layer tree, drawn again here through `CALayer._portalSource`), for
/// a context menu's lifted preview.
final class _PortalView: UIView {
    weak var source: UIView?

    init(source: UIView) {
        self.source = source
        super.init(frame: CGRect(origin: .zero, size: source.bounds.size))
        isUserInteractionEnabled = false
        layer._portalSource = source.layer
    }

    required init?(coder: NSCoder) { fatalError("not archivable") }
}

/// What a context menu lifts: a view of its own (from a preview provider or a targeted preview's view
/// that isn't in a window), or a mirror of a view in place.
@MainActor struct _MenuPreview {
    /// The view shown, sized to `size`.
    var view: UIView
    var size: CGSize
    /// Where the preview starts, in window coordinates (the source view's frame), or nil to center it.
    var origin: CGRect?
    var cornerRadius: CGFloat
    var backgroundColor: UIColor?
    /// The view hidden while the preview stands in for it.
    weak var hiddenSource: UIView?
}

/// Everything a shown menu puts over the window: the backdrop (dimmed for a context menu with a preview,
/// clear for a button's menu), the lifted preview and the menu's panel. Touches outside the menu dismiss it,
/// as on iOS; Android's back gesture does too (`dismissAll`).
final class _MenuPresentation: UIView {
    /// Menus on screen, newest last.
    static var active: [_MenuPresentation] = []

    /// Closes every menu and edit menu (only those in `window` when given); returns whether there was one.
    @discardableResult
    static func dismissAll(in window: UIWindow? = nil, animated: Bool = true) -> Bool {
        var any = false
        for p in active where !p.isDismissing && (window == nil || p.window === window) {
            p.dismiss(animated: animated)
            any = true
        }
        if _EditMenuView.dismissAll(in: window, animated: animated) { any = true }
        return any
    }

    let panel: _MenuPanelView?
    private let panelShadow = UIView()
    private let previewShadow = UIView()
    private let previewClip = UIView()
    private(set) var preview: _MenuPreview?
    /// The rect, in window coordinates, the menu attaches to when there's no preview.
    let sourceRect: CGRect
    let dims: Bool
    /// The menu's `sender` for actions (the button, the bar item).
    var sender: Any?
    /// Where commands go (nil: up the responder chain).
    var commandTarget: Any?
    /// Where commands without a target start up the responder chain (the menu's view), as on iOS; the first
    /// responder when nil or when nothing from here can perform them.
    weak var commandResponder: UIResponder?
    /// Called after an element was chosen and performed.
    var didPerform: ((UIMenuElement) -> Void)?
    /// Called once as the menu starts to go away, and when it's gone.
    var willDismiss: (() -> Void)?
    var didDismiss: (() -> Void)?
    /// A tap on the preview (`willPerformPreviewActionForMenuWith`); nil makes it dismiss.
    var previewTapped: (() -> Void)?
    private(set) var isDismissing = false
    private var presentedSize = CGSize.zero
    /// Whether the menu sits below its preview or source (else above).
    private var menuBelow = true

    init(menu: UIMenu?, in window: UIWindow, sourceRect: CGRect, preview: _MenuPreview?, dims: Bool) {
        panel = menu.map { _MenuPanelView(menu: $0) }
        self.preview = preview
        self.sourceRect = sourceRect
        self.dims = dims
        super.init(frame: window.bounds)
        autoresizingMask = [.flexibleWidth, .flexibleHeight]
        backgroundColor = dims ? UIColor(dynamicProvider: { $0.theme._control(\.menu).backdrop.resolved(with: $0) }) : .clear
        accessibilityViewIsModal = true

        if let preview {
            previewShadow.layer.shadowColor = UIColor.black.cgColor
            previewShadow.layer.shadowOpacity = 0.18
            previewShadow.layer.shadowRadius = 24
            previewShadow.layer.shadowOffset = CGSize(width: 0, height: 8)
            previewShadow.layer.cornerRadius = preview.cornerRadius
            previewShadow.backgroundColor = preview.backgroundColor ?? .clear
            previewClip.layer.cornerRadius = preview.cornerRadius
            previewClip.clipsToBounds = true
            previewClip.backgroundColor = preview.backgroundColor
            previewClip.addSubview(preview.view)
            previewShadow.addSubview(previewClip)
            addSubview(previewShadow)
        }
        if let panel {
            panelShadow.addSubview(panel)
            applyPanelShadow()
            addSubview(panelShadow)
            panel.onActivate = { [weak self] entry in self?.activate(entry) }
            panel.onResize = { [weak self] in
                guard let self else { return }
                self.applyPanelShadow()
                guard self.superview != nil else { return }
                UIView.animate(withDuration: 0.25, delay: 0, options: .allowUserInteraction) { self.layoutMenu() }
            }
        }
    }

    required init?(coder: NSCoder) { fatalError("not archivable") }

    private func applyPanelShadow() {
        guard let panel else { return }
        panel.style.shadow.apply(to: panelShadow.layer)
        panelShadow.layer.cornerRadius = panel.layer.cornerRadius
    }

    // MARK: Showing and hiding

    func present(in window: UIWindow) {
        window.addSubview(self)
        Self.active.append(self)
        preview?.hiddenSource?.layer._isHiddenOutsidePortal = true
        layoutMenu()
        presentedSize = bounds.size
        // The menu grows out of the point it's attached to; the backdrop and preview fade in.
        let backdrop = backgroundColor
        backgroundColor = .clear
        let motion = motion
        panelShadow.alpha = 0
        panelShadow.transform = panelTransform(entering: true)
        if let origin = preview?.origin {
            let f = previewShadow.frame
            previewShadow.transform = CGAffineTransform(translationX: origin.midX - f.midX, y: origin.midY - f.midY)
                .scaledBy(x: origin.width / max(f.width, 1), y: origin.height / max(f.height, 1))
        } else {
            previewShadow.alpha = 0
        }
        UIView.animate(withDuration: 0.2, delay: 0, options: .allowUserInteraction) { self.backgroundColor = backdrop }
        motion.animate(entering: true, options: .allowUserInteraction, movement: {
            self.panelShadow.transform = .identity
            self.previewShadow.transform = .identity
        }, fade: {
            self.panelShadow.alpha = 1
            self.previewShadow.alpha = 1
        })
        UIAccessibility.post(notification: .screenChanged, argument: panel)
    }

    /// Closes the menu; `completion` runs once it's gone.
    func dismiss(animated: Bool = true, completion: (() -> Void)? = nil) {
        guard !isDismissing else { return }
        isDismissing = true
        willDismiss?()
        let finish = { [weak self] in
            guard let self else { return }
            self.preview?.hiddenSource?.layer._isHiddenOutsidePortal = false
            self.preview?.view.removeFromSuperview()
            self.removeFromSuperview()
            Self.active.removeAll { $0 === self }
            self.didDismiss?()
            completion?()
            UIAccessibility.post(notification: .screenChanged, argument: nil)
        }
        guard animated, window != nil else { finish(); return }
        motion.animate(entering: false, movement: {
            self.panelShadow.transform = self.panelTransform(entering: false)
            if let origin = self.preview?.origin {
                // The preview settles back where its source is.
                let f = self.previewShadow.frame
                self.previewShadow.transform = CGAffineTransform(translationX: origin.midX - f.midX, y: origin.midY - f.midY)
                    .scaledBy(x: origin.width / max(f.width, 1), y: origin.height / max(f.height, 1))
            }
        }, fade: {
            self.backgroundColor = .clear
            self.panelShadow.alpha = 0
            if self.preview?.origin == nil { self.previewShadow.alpha = 0 }
        }, completion: finish)
    }

    private var motion: UITheme.Motion.Popup { traitCollection.theme._motion(\.menu) }

    private func panelTransform(entering: Bool) -> CGAffineTransform {
        guard !traitCollection.theme._reducesMotion else { return .identity }
        return motion.transform(entering: entering, frame: panelShadow.frame, source: preview == nil ? sourceRect : previewShadow.frame)
    }

    // MARK: Layout

    override func layoutSubviews() {
        super.layoutSubviews()
        if presentedSize != .zero, bounds.size != presentedSize {
            // The window turned or resized: the menu's anchor has moved, so it closes, as on iOS.
            dismiss(animated: false)
        }
    }

    /// Places the preview and the panel: the menu below its preview or source if it fits, else above,
    /// lined up with the side the source is on, all inside the safe area. A preview too tall to leave room for
    /// the menu shrinks.
    func layoutMenu() {
        let safe = bounds.inset(by: window?.safeAreaInsets ?? .zero).insetBy(dx: 8, dy: 8)._clearingKeyboard(in: bounds)
        let width = panel?.fit(in: safe.width) ?? 0
        let menuContent = panel?.contentHeight ?? 0
        let gap: CGFloat = panel == nil ? 0 : (preview == nil ? 8 : 16)

        if let preview {
            var size = preview.size
            if size.width > safe.width { size = CGSize(width: safe.width, height: size.height * safe.width / size.width) }
            // Keep at least a few rows of menu in view; the preview gives way.
            let menuHeight = min(menuContent, max(safe.height * 0.45, min(menuContent, safe.height - size.height - gap)))
            let roomForPreview = safe.height - menuHeight - gap
            if size.height > roomForPreview, roomForPreview > 40 {
                let s = roomForPreview / size.height
                size = CGSize(width: size.width * s, height: size.height * s)
            }
            let start = preview.origin ?? CGRect(x: safe.midX - size.width / 2, y: safe.midY - (size.height + gap + menuHeight) / 2,
                                                  width: size.width, height: size.height)
            var px = start.midX - size.width / 2
            px = max(safe.minX, min(px, safe.maxX - size.width))
            let total = size.height + gap + menuHeight
            var py = start.minY + (start.height - size.height) / 2
            py = max(safe.minY, min(py, safe.maxY - total))
            previewShadow.transform = .identity
            previewShadow.frame = CGRect(x: px, y: py, width: size.width, height: size.height)
            previewClip.frame = previewShadow.bounds
            preview.view.frame = previewClip.bounds
            menuBelow = true
            placePanel(width: width, height: menuHeight, top: py + size.height + gap, attachedTo: previewShadow.frame, safe: safe)
        } else {
            let below = safe.maxY - (sourceRect.maxY + gap)
            let above = sourceRect.minY - gap - safe.minY
            menuBelow = below >= menuContent || below >= above
            let height = min(menuContent, max(0, menuBelow ? below : above))
            let top = menuBelow ? sourceRect.maxY + gap : sourceRect.minY - gap - height
            placePanel(width: width, height: height, top: top, attachedTo: sourceRect, safe: safe)
        }
    }

    private func placePanel(width: CGFloat, height: CGFloat, top: CGFloat, attachedTo anchor: CGRect, safe: CGRect) {
        guard let panel else { return }
        // Lined up with the anchor's leading edge when it's on the left half, else its trailing edge.
        var x = anchor.midX <= bounds.midX ? anchor.minX : anchor.maxX - width
        x = max(safe.minX, min(x, safe.maxX - width))
        let t = panelShadow.transform
        panelShadow.transform = .identity
        panelShadow.frame = CGRect(x: x, y: top, width: width, height: height)
        panelShadow.transform = t
        panel.frame = panelShadow.bounds
    }

    // MARK: Choosing

    private func activate(_ entry: _MenuEntry) {
        guard !isDismissing, let panel else { return }
        switch entry.kind {
        case .submenu(let menu):
            panel.toggle(menu)
            return
        case .collapse:
            panel.collapse()
            return
        case .loading:
            return
        case .leaf:
            break
        }
        guard let element = entry.element, !entry.isDisabled else { return }
        // A single-selection menu turns the chosen element on and its siblings off.
        if let parent = entry.parent, parent.options.contains(.singleSelection), let leaf = element as? any UIMenuLeaf {
            for case let sibling as any UIMenuLeaf in parent.children where sibling !== leaf { sibling.state = .off }
            leaf.state = .on
        }
        let keepsOpen = (element as? any UIMenuLeaf)?.attributes.contains(.keepsMenuPresented) ?? false
        if keepsOpen {
            panel.rebuild()
        } else {
            dismiss()
        }
        var target = commandTarget
        if target == nil, let command = element as? UICommand, let responder = commandResponder {
            target = responder.target(forAction: command.action, withSender: command)
        }
        Self.perform(element, sender: sender, target: target)
        didPerform?(element)
    }

    static func perform(_ element: UIMenuElement, sender: Any?, target: Any?) {
        if let action = element as? UIAction {
            action._perform(sender: sender)
        } else if let command = element as? UICommand {
            command.performWithSender(sender, target: target)
        } else if let leaf = element as? any UIMenuLeaf {
            leaf.performWithSender(sender, target: target)
        }
    }

    /// A finger from elsewhere (still down after the long press or button touch that opened the menu).
    func track(windowPoint: CGPoint, ended: Bool) {
        guard let panel, !isDismissing else { return }
        panel.track(convert(windowPoint, to: panel), ended: ended)
    }

    func replaceMenu(_ menu: UIMenu) {
        panel?.replaceMenu(menu)
        layoutMenu()
    }

    // MARK: Touches outside the menu

    private var touchOnPreview = false

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touches.first else { return }
        touchOnPreview = preview != nil && previewShadow.frame.contains(t.location(in: self))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touches.first else { return }
        if touchOnPreview, previewShadow.frame.contains(t.location(in: self)), let previewTapped {
            previewTapped()
        } else {
            dismiss()
        }
        touchOnPreview = false
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { touchOnPreview = false }

    override func accessibilityPerformEscape() -> Bool {
        dismiss()
        return true
    }
}

extension CGRect {
    /// This area (in a full-screen window's coordinates) less the part the soft keyboard covers, so menus
    /// stay above it.
    @MainActor func _clearingKeyboard(in bounds: CGRect) -> CGRect {
        let keyboardTop = bounds.maxY - _KeyboardFrames.height - 8
        guard _KeyboardFrames.height > 0, maxY > keyboardTop, keyboardTop - minY > 120 else { return self }
        return CGRect(x: minX, y: minY, width: width, height: keyboardTop - minY)
    }
}
