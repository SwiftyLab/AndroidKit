import Foundation
import CoreGraphics
import UIKitFoundationShims
import UIKitPlatform
import FoundationNetworking
import QuartzCore
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

// Custom rotors and location descriptors. TalkBack has no rotor, so each rotor of the focused element or of
// a container around it becomes two entries in TalkBack's actions menu, "Next <rotor>" and "Previous
// <rotor>", which run the rotor's search from the focused element and move the screen reader's focus to the
// item it finds (see `_AccessibilityActions.customActions(of:)`).

/// A way to move through related items (headings, misspellings, search results) that VoiceOver offers in
/// its rotor.
@preconcurrency @MainActor open class UIAccessibilityCustomRotor: NSObject {
    private var _name: String
    private var _attributedName: NSAttributedString?
    private var _systemType: UIAccessibilityCustomRotor.SystemRotorType = .none
    /// What the search last found (its element is held weakly).
    private var _lastResult: UIAccessibilityCustomRotorItemResult?
    open var itemSearchBlock: UIAccessibilityCustomRotor.Search

    public init(name: String, itemSearch itemSearchBlock: @escaping UIAccessibilityCustomRotor.Search) {
        _name = name
        self.itemSearchBlock = itemSearchBlock
        super.init()
    }

    public init(attributedName: NSAttributedString, itemSearch itemSearchBlock: @escaping UIAccessibilityCustomRotor.Search) {
        _name = attributedName.string
        _attributedName = attributedName
        self.itemSearchBlock = itemSearchBlock
        super.init()
    }

    /// A rotor of one of VoiceOver's own kinds (headings, links, …): its name is the kind's, as VoiceOver says it.
    public init(systemType type: UIAccessibilityCustomRotor.SystemRotorType, itemSearch itemSearchBlock: @escaping UIAccessibilityCustomRotor.Search) {
        _name = Self.name(of: type)
        _systemType = type
        self.itemSearchBlock = itemSearchBlock
        super.init()
    }

    public override init() {
        _name = ""
        itemSearchBlock = { _ in nil }
        super.init()
    }

    open var name: String {
        get { _name }
        set { _name = newValue; _attributedName = nil; _AccessibilityTree.setNeedsUpdate() }
    }

    open var attributedName: NSAttributedString {
        get { _attributedName ?? NSAttributedString(string: _name) }
        set { _attributedName = newValue; _name = newValue.string; _AccessibilityTree.setNeedsUpdate() }
    }

    open var systemRotorType: UIAccessibilityCustomRotor.SystemRotorType { _systemType }

    static func name(of type: SystemRotorType) -> String {
        switch type {
        case .none: return ""
        case .link: return "Links"
        case .visitedLink: return "Visited Links"
        case .heading: return "Headings"
        case .headingLevel1, .headingLevel2, .headingLevel3, .headingLevel4, .headingLevel5, .headingLevel6:
            return "Headings Level \(type.rawValue - SystemRotorType.headingLevel1.rawValue + 1)"
        case .boldText: return "Bold Text"
        case .italicText: return "Italic Text"
        case .underlineText: return "Underlined Text"
        case .misspelledWord: return "Misspelled Words"
        case .image: return "Images"
        case .textField: return "Text Fields"
        case .table: return "Tables"
        case .list: return "Lists"
        case .landmark: return "Landmarks"
        }
    }

    /// Runs the search from `element` and moves the screen reader's focus to what it finds. Returns whether it
    /// found something.
    func _move(from element: UIResponder, direction: Direction) -> Bool {
        let predicate = UIAccessibilityCustomRotorSearchPredicate()
        // The search continues from the range it last found in this element (the next misspelled word, not the
        // first one again); from anywhere else it starts at the element.
        let range = _lastResult?.targetElement === element ? _lastResult?.targetRange : nil
        predicate.currentItem = UIAccessibilityCustomRotorItemResult(targetElement: element, targetRange: range)
        predicate.searchDirection = direction
        guard let result = itemSearchBlock(predicate), let target = result.targetElement else { return false }
        _lastResult = result
        // A text range selects that text in the target, as VoiceOver's rotor does.
        if let range = result.targetRange, let input = target as? UITextInput { input.selectedTextRange = range }
        UIAccessibility.post(notification: .layoutChanged, argument: target)
        return true
    }

    // MARK: @generated stubs begin UIAccessibilityCustomRotor
    // MARK: @generated stubs end
}

/// What a rotor's search found: an element, and optionally a range of its text.
@preconcurrency @MainActor open class UIAccessibilityCustomRotorItemResult: NSObject {
    open weak var targetElement: (any NSObjectProtocol)?
    open var targetRange: UITextRange?

    public init(targetElement: any NSObjectProtocol, targetRange: UITextRange?) {
        self.targetElement = targetElement
        self.targetRange = targetRange
        super.init()
    }

    public override init() { super.init() }

    // MARK: @generated stubs begin UIAccessibilityCustomRotorItemResult
    // MARK: @generated stubs end
}

/// What a rotor's search starts from: the current item and the direction.
@preconcurrency @MainActor open class UIAccessibilityCustomRotorSearchPredicate: NSObject {
    open var currentItem = UIAccessibilityCustomRotorItemResult()
    open var searchDirection: UIAccessibilityCustomRotor.Direction = .next

    public override init() { super.init() }

    // MARK: @generated stubs begin UIAccessibilityCustomRotorSearchPredicate
    // MARK: @generated stubs end
}

/// A named point in a view, for VoiceOver's drag and drop. Android's screen readers have no accessible drag
/// and drop, so descriptors are kept (`accessibilityDragSourceDescriptors`, `accessibilityDropPointDescriptors`)
/// without being offered.
@preconcurrency @MainActor open class UIAccessibilityLocationDescriptor: NSObject {
    private let _attributedName: NSAttributedString
    private let _point: CGPoint
    private weak var _view: UIView?

    public init(attributedName: NSAttributedString, point: CGPoint, in view: UIView) {
        _attributedName = attributedName
        _point = point
        _view = view
        super.init()
    }

    open var attributedName: NSAttributedString { _attributedName }
    /// In the view's coordinates.
    open var point: CGPoint { _point }
    open var view: UIView? { _view }

    public convenience init(name: String, point: CGPoint, in view: UIView) {
        self.init(attributedName: NSAttributedString(string: name), point: point, in: view)
    }

    /// The view's activation point (its center unless it says otherwise).
    public convenience init(name: String, view: UIView) {
        let screenPoint = view.accessibilityActivationPoint
        let point: CGPoint
        if let window = view.window {
            point = view.convert(CGPoint(x: screenPoint.x - window.frame.minX, y: screenPoint.y - window.frame.minY), from: nil)
        } else {
            point = CGPoint(x: view.bounds.midX, y: view.bounds.midY)
        }
        self.init(attributedName: NSAttributedString(string: name), point: point, in: view)
    }

    public override init() {
        _attributedName = NSAttributedString(string: "")
        _point = .zero
        super.init()
    }

    open var name: String { attributedName.string }

    // MARK: @generated stubs begin UIAccessibilityLocationDescriptor
    // MARK: @generated stubs end
}

extension _AccessibilityActions {
    /// The rotors that apply to an element: its own, then its containers'.
    static func rotors(of element: UIResponder) -> [UIAccessibilityCustomRotor] {
        var result: [UIAccessibilityCustomRotor] = []
        var current: UIResponder? = element
        var steps = 0
        while let r = current, steps < 64 {
            for rotor in r.accessibilityCustomRotors ?? [] where !result.contains(where: { $0 === rotor }) && !rotor.name.isEmpty {
                result.append(rotor)
            }
            current = (r as? UIView)?.superview ?? (r as? UIAccessibilityElement)?.accessibilityContainer as? UIResponder
            steps += 1
        }
        return result
    }

    /// "Next …" and "Previous …" for each rotor, which TalkBack lists with the custom actions.
    static func rotorActions(of element: UIResponder) -> [UIAccessibilityCustomAction] {
        rotors(of: element).flatMap { rotor -> [UIAccessibilityCustomAction] in
            [UIAccessibilityCustomAction(name: "Next \(rotor.name)") { [weak element, weak rotor] _ in
                guard let element, let rotor else { return false }
                return rotor._move(from: element, direction: .next)
            }, UIAccessibilityCustomAction(name: "Previous \(rotor.name)") { [weak element, weak rotor] _ in
                guard let element, let rotor else { return false }
                return rotor._move(from: element, direction: .previous)
            }]
        }
    }
}
