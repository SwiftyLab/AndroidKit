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

// Writing Tools (Apple Intelligence's proofreading and rewriting) don't exist on Android. These types behave as
// they do on an iPhone without Apple Intelligence: `isWritingToolsAvailable` is false, a coordinator keeps the
// values it's given but stays `.inactive` with `behavior` `.none`, never calls its delegate, and its animation
// and grammar requests do nothing (`startTextAnimation` returns nil).

@preconcurrency @MainActor open class UIWritingToolsCoordinator: NSObject, UIInteraction {
    private weak var _delegate: (any UIWritingToolsCoordinator.Delegate)?
    private weak var _view: UIView?

    public init(delegate: (any UIWritingToolsCoordinator.Delegate)?) {
        _delegate = delegate
        super.init()
    }

    public override init() { super.init() }

    /// False: Android has no Writing Tools.
    open class var isWritingToolsAvailable: Bool { false }

    open var delegate: (any UIWritingToolsCoordinator.Delegate)? { _delegate }
    open var view: UIView? { _view }
    open func willMove(to view: UIView?) {}
    open func didMove(to view: UIView?) { _view = view }

    /// Stored; the effective behavior is `.none`.
    open var preferredBehavior: UIWritingToolsBehavior = .default
    open var behavior: UIWritingToolsBehavior { .none }
    /// Stored; the effective options are empty.
    open var preferredResultOptions: UIWritingToolsResultOptions = []
    open var resultOptions: UIWritingToolsResultOptions { [] }
    open var state: UIWritingToolsCoordinator.State { .inactive }

    private weak var _effectContainerView: UIView?
    private weak var _decorationContainerView: UIView?
    /// The view to show effects in; the coordinator's view unless set.
    open var effectContainerView: UIView? {
        get { _effectContainerView ?? _view }
        set { _effectContainerView = newValue }
    }
    open var decorationContainerView: UIView? {
        get { _decorationContainerView ?? _view }
        set { _decorationContainerView = newValue }
    }
    open var includesTextListMarkers = true

    open func stopWritingTools() {}
    open func cancelTextAnimations(identifiers: [UUID]) {}
    open func updateForReflowedTextInContextWithIdentifier(_ contextID: UUID) {}
    open func updateRange(_ range: NSRange, with replacementText: NSAttributedString, reason: UIWritingToolsCoordinator.TextUpdateReason,
                          forContextWithIdentifier contextID: UUID) {}

    /// Nil: no animation runs.
    @discardableResult
    open func startTextAnimation(_ textAnimation: UIWritingToolsCoordinator.TextAnimation, for range: NSRange,
                                 in context: UIWritingToolsCoordinator.Context, writingDirection: NSWritingDirection) -> UUID? { nil }

    /// False: there's no grammar presentation to show.
    @discardableResult
    open func showGrammarPresentation(for range: NSRange, in context: UIWritingToolsCoordinator.Context) -> Bool { false }

    // MARK: @generated stubs begin UIWritingToolsCoordinator
    // MARK: @generated stubs end
}

extension UIWritingToolsCoordinator {
    /// A piece of the text a delegate hands Writing Tools: its text and the range of it that matters.
    open class Context: NSObject {
        private let _attributedString: NSAttributedString
        private let _range: NSRange
        private let _identifier = UUID()

        public init(attributedString: NSAttributedString, range: NSRange) {
            _attributedString = attributedString._ownCopy()
            _range = range
            super.init()
        }

        public override init() {
            _attributedString = NSAttributedString(string: "")
            _range = NSRange(location: 0, length: 0)
            super.init()
        }

        open var attributedString: NSAttributedString { _attributedString }
        open var range: NSRange { _range }
        open var identifier: UUID { _identifier }
        /// The range Writing Tools would work on: the given one, as nothing refines it here.
        open var resolvedRange: NSRange { _range }

        // MARK: @generated stubs begin UIWritingToolsCoordinator.Context
        // MARK: @generated stubs end
    }

    /// Timing for a replacement's animation. The coordinator never makes one here.
    open class AnimationParameters: NSObject {
        open var completionHandler: (() -> Void)?
        open var progressHandler: ((Float) -> Void)?
        open var delay: CGFloat { 0 }
        open var duration: CGFloat { 0 }

        // MARK: @generated stubs begin UIWritingToolsCoordinator.AnimationParameters
        // MARK: @generated stubs end
    }
}

/// iOS's description of a text animation type, for logging.
@discardableResult
public func UIWritingToolsCoordinatorTextAnimationDebugDescription(_ animationType: UIWritingToolsCoordinator.TextAnimation) -> String {
    switch animationType {
    case .anticipate: return "Awaiting-new-text animation"
    case .remove: return "Text removal animation"
    case .insert: return "Text insertion animation"
    default: return "Unknown text animation"
    }
}

// MARK: - Scribble

/// Handwriting into text fields with Apple Pencil. Android has no Pencil, so as on an iPhone the interaction
/// never begins: it keeps its delegate and view, `isHandlingWriting` stays false, and the delegate is never
/// called.
@preconcurrency @MainActor open class UIScribbleInteraction: NSObject, UIInteraction {
    private weak var _delegate: (any UIScribbleInteractionDelegate)?
    private weak var _view: UIView?

    public init(delegate: any UIScribbleInteractionDelegate) {
        _delegate = delegate
        super.init()
    }

    public override init() { super.init() }

    open var delegate: (any UIScribbleInteractionDelegate)? { _delegate }
    open var view: UIView? { _view }
    open func willMove(to view: UIView?) {}
    open func didMove(to view: UIView?) { _view = view }
    open var isHandlingWriting: Bool { false }
    /// False: there's no Pencil to expect input from.
    open class var isPencilInputExpected: Bool { false }

    // MARK: @generated stubs begin UIScribbleInteraction
    // MARK: @generated stubs end
}

/// Scribble into views that only become text fields when written into. As with `UIScribbleInteraction`, it
/// never begins on Android.
@preconcurrency @MainActor open class UIIndirectScribbleInteraction<Delegate>: NSObject, UIInteraction where Delegate: UIIndirectScribbleInteractionDelegate {
    private weak var _delegate: Delegate?
    private weak var _view: UIView?

    @preconcurrency @MainActor public init(delegate: Delegate) {
        _delegate = delegate
        super.init()
    }

    public override init() { super.init() }

    @preconcurrency @MainActor public var delegate: Delegate? { _delegate }
    @preconcurrency @MainActor public var view: UIView? { _view }
    @preconcurrency @MainActor public func willMove(to view: UIView?) {}
    @preconcurrency @MainActor public func didMove(to view: UIView?) { _view = view }
    @preconcurrency @MainActor public var isHandlingWriting: Bool { false }

    // MARK: @generated stubs begin UIIndirectScribbleInteraction
    // MARK: @generated stubs end
}
