// Before-and-after tests of the migration, on small generic snippets.
import Foundation
import ObjCMigrateCore
import Testing

/// Migrates `files` (name to text) together and gives each migrated text, checking that a second run changes
/// nothing more.
func migrate(
    _ files: [String: String], mode: MigrationMode = .shared, preconcurrency: Bool = true, imports: Bool = true
) -> [String: FileResult] {
    let migrator = Migrator(options: MigrationOptions(mode: mode, preconcurrencyTargets: preconcurrency, addsImports: imports))
    let sources = files.sorted { $0.key < $1.key }.map { SourceFile(path: $0.key, text: $0.value) }
    let results = migrator.migrate(sources)
    let again = migrator.migrate(results.map { SourceFile(path: $0.path, text: $0.migrated) })
    for (first, second) in zip(results, again) {
        #expect(second.migrated == first.migrated, "a second run changed \(first.path)")
    }
    return Dictionary(uniqueKeysWithValues: results.map { ($0.path, $0) })
}

func migrate(_ source: String, mode: MigrationMode = .shared, preconcurrency: Bool = true, imports: Bool = true) -> FileResult {
    migrate(["A.swift": source], mode: mode, preconcurrency: preconcurrency, imports: imports)["A.swift"]!
}

struct SelectorTests {
    let source = """
    import UIKit

    class ProfileViewController: UIViewController {
        let closeButton = UIButton()
        private lazy var tap = UITapGestureRecognizer(target: self, action: #selector(tapped(_:)))

        override func viewDidLoad() {
            super.viewDidLoad()
            // The button closes the screen.
            closeButton.addTarget(self, action: #selector(close), for: .touchUpInside)
            [closeButton].forEach { $0.addTarget(self, action: #selector(close), for: .touchUpInside) }
        }

        @objc private func close() { dismiss(animated: true) }
        @objc(legacyTap:) func tapped(_ gesture: UITapGestureRecognizer) {}
        func unrelated() {}
    }

    final class Plain: NSObject {
        @objc func notATarget() {}
    }
    """

    @Test func sharedCodeKeepsTheObjCFormsForIOS() {
        let result = migrate(source)
        #expect(result.migrated == """
        import UIKit
        import ObjectiveC

        #if !_runtime(_ObjC)
        @SelectorTarget(preconcurrency: true)
        #endif
        class ProfileViewController: UIViewController {
            let closeButton = UIButton()
            #if _runtime(_ObjC)
            private lazy var tap = UITapGestureRecognizer(target: self, action: #selector(tapped(_:)))
            #else
            private lazy var tap = UITapGestureRecognizer(target: self, action: Selector("legacyTap:"))
            #endif

            override func viewDidLoad() {
                super.viewDidLoad()
                // The button closes the screen.
                #if _runtime(_ObjC)
                closeButton.addTarget(self, action: #selector(close), for: .touchUpInside)
                #else
                closeButton.addTarget(self, action: #Selector(close), for: .touchUpInside)
                #endif
                [closeButton].forEach {
                    #if _runtime(_ObjC)
                    $0.addTarget(self, action: #selector(close), for: .touchUpInside)
                    #else
                    $0.addTarget(self, action: #Selector(close), for: .touchUpInside)
                    #endif
                }
            }

            #if _runtime(_ObjC)
            @objc
            #endif
            private func close() { dismiss(animated: true) }
            #if _runtime(_ObjC)
            @objc(legacyTap:)
            #endif
            func tapped(_ gesture: UITapGestureRecognizer) {}
            func unrelated() {}
        }

        final class Plain: NSObject {
            #if _runtime(_ObjC)
            @objc
            #endif
            func notATarget() {}
        }
        """)
        #expect(result.changes[.selector] == 3)
        #expect(result.changes[.selectorTarget] == 1)
        #expect(result.findings.isEmpty)
    }

    @Test func importsCanBeLeftToTheTarget() {
        // For a target that imports ObjectiveC with `-import-module`, no file gets an import of it.
        for mode in MigrationMode.allCases {
            let result = migrate(source, mode: mode, imports: false)
            #expect(!result.migrated.contains("ObjectiveC"))
            #expect(result.migrated.hasPrefix("import UIKit\n\n"))
            #expect(result.changes[.importAdded] == nil)
            #expect(result.changes[.selectorTarget] == 1)
            let withImports = migrate(source, mode: mode).migrated
            #expect(result.migrated == withImports.replacingOccurrences(of: "import ObjectiveC\n", with: ""))
        }
    }

    @Test func anAndroidCopyHasNoIfs() {
        let result = migrate(source, mode: .android, preconcurrency: false)
        #expect(result.migrated == """
        import UIKit
        import ObjectiveC

        @SelectorTarget
        class ProfileViewController: UIViewController {
            let closeButton = UIButton()
            private lazy var tap = UITapGestureRecognizer(target: self, action: Selector("legacyTap:"))

            override func viewDidLoad() {
                super.viewDidLoad()
                // The button closes the screen.
                closeButton.addTarget(self, action: #Selector(close), for: .touchUpInside)
                [closeButton].forEach { $0.addTarget(self, action: #Selector(close), for: .touchUpInside) }
            }

            private func close() { dismiss(animated: true) }
            @SelectorName("legacyTap:")
            func tapped(_ gesture: UITapGestureRecognizer) {}
            func unrelated() {}
        }

        final class Plain: NSObject {
            func notATarget() {}
        }
        """)
    }

    /// `@SelectorTarget`'s extension is at file scope, where a `private` nested type can't be named.
    @Test func aPrivateNestedTargetBecomesFileprivate() {
        let result = migrate("""
        import UIKit
        final class Rating: UIView {
            private class Star: UIControl {
                func setUp() { addTarget(self, action: #selector(tapped), for: .touchUpInside) }
                @objc private func tapped() {}
            }
        }
        extension Rating {
            private final class Bar: UIControl {
                func setUp() { addTarget(self, action: #selector(tapped), for: .touchUpInside) }
                @objc func tapped() {}
            }
        }
        private final class Loose: UIControl {
            func setUp() { addTarget(self, action: #selector(tapped), for: .touchUpInside) }
            @objc func tapped() {}
        }
        """, mode: .android, preconcurrency: false)
        #expect(result.migrated == """
        import UIKit
        import ObjectiveC
        final class Rating: UIView {
            @SelectorTarget
            fileprivate class Star: UIControl {
                func setUp() { addTarget(self, action: #Selector(tapped), for: .touchUpInside) }
                private func tapped() {}
            }
        }
        extension Rating {
            @SelectorTarget
            fileprivate final class Bar: UIControl {
                func setUp() { addTarget(self, action: #Selector(tapped), for: .touchUpInside) }
                func tapped() {}
            }
        }
        @SelectorTarget
        private final class Loose: UIControl {
            func setUp() { addTarget(self, action: #Selector(tapped), for: .touchUpInside) }
            func tapped() {}
        }
        """)
        #expect(result.changes[.widenedAccess] == 2)
        #expect(result.changes[.selectorTarget] == 3)
    }

    @Test func sharedCodeWidensANestedTargetForBothPlatforms() {
        let result = migrate("""
        import UIKit
        final class Rating: UIView {
            private class Star: UIControl {
                func setUp() { addTarget(self, action: #selector(tapped), for: .touchUpInside) }
                @objc func tapped() {}
            }
        }
        """)
        #expect(result.migrated.contains("""
            #if !_runtime(_ObjC)
            @SelectorTarget(preconcurrency: true)
            #endif
            fileprivate class Star: UIControl {
        """))
        #expect(!result.migrated.contains(" private class Star"))
    }

    @Test func accessorsAndKeyPathsNameTheirType() {
        let result = migrate("""
        import UIKit
        final class Cell: UITableViewCell {
            @objc var title: String = ""
            func observe() {
                let a = #selector(getter: Cell.title)
                let b = #keyPath(Cell.title)
                let c = #keyPath(title)
            }
        }
        """, mode: .android)
        #expect(result.migrated.contains("let a = #Selector(getter: \\Cell.title)"))
        #expect(result.migrated.contains("let b = #KeyPath(\\Cell.title)"))
        #expect(result.migrated.contains("let c = #keyPath(title)"))
        #expect(result.migrated.contains("@SelectorTarget(preconcurrency: true)\nfinal class Cell"))
        #expect(result.findings.map(\.kind) == [.selector])
    }

    @Test func platformClausesAreRespected() {
        let result = migrate("""
        import UIKit
        final class Screen: UIViewController {
            @objc func done() {}
            func wire(_ button: UIButton) {
                #if os(iOS)
                button.addTarget(self, action: #selector(done), for: .touchUpInside)
                #else
                button.addTarget(self, action: #selector(done), for: .touchUpInside)
                #endif
            }
        }
        """)
        // `#else` of `#if os(iOS)` is compiled for macOS too, so it keeps `#selector` for it.
        #expect(result.migrated.contains("""
                #if os(iOS)
                button.addTarget(self, action: #selector(done), for: .touchUpInside)
                #else
                #if _runtime(_ObjC)
                button.addTarget(self, action: #selector(done), for: .touchUpInside)
                #else
                button.addTarget(self, action: #Selector(done), for: .touchUpInside)
                #endif
                #endif
        """))
    }

    @Test func conditionsAreWeighedOnEachPlatform() {
        let result = migrate("""
        import UIKit
        final class Panel: UIView {
            @objc func shake() {}
            func arm() {
                #if !targetEnvironment(macCatalyst)
                addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(shake)))
                #endif
                #if !os(Linux)
                addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(shake)))
                #endif
                #if os(Android)
                addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(shake)))
                #elseif os(Linux)
                addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(shake)))
                #endif
            }
        }
        """)
        // iOS compiles the first two, and so does Android (where `os(Linux)` is false): both are split.
        #expect(result.migrated.contains("""
                #if !targetEnvironment(macCatalyst)
                #if _runtime(_ObjC)
                addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(shake)))
                #else
                addGestureRecognizer(UITapGestureRecognizer(target: self, action: #Selector(shake)))
                #endif
                #endif
                #if !os(Linux)
                #if _runtime(_ObjC)
        """))
        // Only Android compiles `os(Android)`, and nothing here compiles `os(Linux)`.
        #expect(result.migrated.contains("""
                #if os(Android)
                addGestureRecognizer(UITapGestureRecognizer(target: self, action: #Selector(shake)))
                #elseif os(Linux)
                addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(shake)))
                #endif
        """))
    }

    @Test func selectorAPIsBringTheImport() {
        let result = migrate("""
        import Foundation
        final class Poller: NSObject {
            var timer: Timer?
            func start() {
                timer = Timer.scheduledTimer(timeInterval: 1, target: self, selector: Selector(("tick")), userInfo: nil, repeats: true)
                objc_setAssociatedObject(self, &key, 1, .OBJC_ASSOCIATION_RETAIN)
            }
        }
        """, mode: .android)
        #expect(result.migrated.hasPrefix("import Foundation\nimport ObjectiveC\n"))
    }
}

struct ExtensionTargetTests {
    @Test func methodsInExtensionsGetForwarders() {
        let results = migrate([
            "Screen.swift": """
            import UIKit
            class Screen: UIViewController {
                func wire(_ button: UIButton) {
                    button.addTarget(self, action: #selector(reload(_:)), for: .touchUpInside)
                    button.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)
                    button.addTarget(self, action: #selector(hidden), for: .touchUpInside)
                }
            }
            extension Screen {
                @objc func reload(_ sender: UIButton) {}
            }
            """,
            "Helpers.swift": """
            import UIKit
            extension UIViewController {
                @objc func closeTapped() { dismiss(animated: true) }
            }
            extension Screen {
                @objc private func hidden() {}
            }
            """,
        ], mode: .android, preconcurrency: false)
        let screen = results["Screen.swift"]!
        #expect(screen.migrated.contains("""
            /// Answers to the selector of `reload(_:)`, declared in an extension that @SelectorTarget can't see.
            @SelectorName(sameAs: "reload(_:)") private func _forwardSelector_reload__(_ a0: UIButton) { reload(a0) }

            /// Answers to the selector of `closeTapped()`, declared in an extension that @SelectorTarget can't see.
            @SelectorName(sameAs: "closeTapped()") private func _forwardSelector_closeTapped() { closeTapped() }
        }
        """))
        #expect(screen.migrated.contains("@SelectorTarget\nclass Screen"))
        let helpers = results["Helpers.swift"]!
        #expect(helpers.findings.map(\.kind) == [.extensionTarget])
        #expect(helpers.findings.first?.line == 6)
    }
}

extension ExtensionTargetTests {
    @Test func overridesOfExtensionMethodsAreReported() {
        let result = migrate("""
        import UIKit
        class Base: UIViewController {}
        extension Base {
            @objc func refresh() {}
        }
        final class Child: Base {
            override func refresh() {}
        }
        """)
        #expect(result.findings.map(\.kind) == [.extensionTarget])
        #expect(result.findings.first?.line == 7)
    }
}

struct ProtocolTests {
    let source = """
    import UIKit

    @objc public protocol PickerDelegate {
        func picker(_ picker: Picker, didPick index: Int)
        @objc optional func pickerDidCancel(_ picker: Picker)
        @objc optional func picker(_ picker: Picker, heightFor index: Int) -> CGFloat
        @objc optional func title(for picker: Picker) -> String?
        @objc optional func load(_ picker: Picker, completion: @escaping () -> Void)
        @objc optional var accent: UIColor? { get }
        @objc optional var spacing: CGFloat { get }
    }

    public final class Picker: UIView {
        public weak var delegate: PickerDelegate?
        func update() {
            delegate?.pickerDidCancel?(self)
            let height = delegate?.picker?(self, heightFor: 0) ?? 44
            let length = delegate?.title?(for: self)?.count
            let text = delegate?.picker?(self, heightFor: 1).description
            delegate?.title?(for: self)
            delegate!.pickerDidCancel!(self)
            delegate?.load?(self) { }
            if delegate?.pickerDidCancel != nil {}
            _ = (height, length, text)
        }
    }
    """

    @Test func optionalRequirementsGetDefaults() {
        let result = migrate(source, mode: .android)
        #expect(result.migrated == """
        import UIKit

        public protocol PickerDelegate: AnyObject {
            func picker(_ picker: Picker, didPick index: Int)
            func pickerDidCancel(_ picker: Picker)
            func picker(_ picker: Picker, heightFor index: Int) throws -> CGFloat
            func title(for picker: Picker) throws -> String?
            func load(_ picker: Picker, completion: @escaping () -> Void)
            var accent: UIColor? { get }
            var spacing: CGFloat { get throws }
        }

        // Stand in for the protocol's optional requirements, which Swift without Objective-C doesn't have.
        extension PickerDelegate {
            public func pickerDidCancel(_ picker: Picker) {}
            public func picker(_ picker: Picker, heightFor index: Int) throws -> CGFloat { throw CocoaError(.featureUnsupported) }
            public func title(for picker: Picker) throws -> String? { throw CocoaError(.featureUnsupported) }
            public func load(_ picker: Picker, completion: @escaping () -> Void) {}
            public var accent: UIColor? { nil }
            public var spacing: CGFloat { get throws { throw CocoaError(.featureUnsupported) } }
        }

        public final class Picker: UIView {
            public weak var delegate: PickerDelegate?
            func update() {
                delegate?.pickerDidCancel(self)
                let height = (try? delegate?.picker(self, heightFor: 0)) ?? 44
                let length = (try? delegate?.title(for: self))?.count
                let text = (try? delegate?.picker(self, heightFor: 1))?.description
                _ = try? delegate?.title(for: self)
                delegate!.pickerDidCancel(self)
                delegate?.load(self) { }
                if delegate?.pickerDidCancel != nil {}
                _ = (height, length, text)
            }
        }
        """)
        #expect(result.changes[.optionalRequirement] == 6)
        #expect(result.changes[.optionalCall] == 7)
        #expect(result.findings.map(\.kind) == [.optionalRequirement, .optionalRequirement])
    }

    @Test func sharedCodeKeepsObjCProtocolsForIOS() {
        let result = migrate("""
        import UIKit

        /// Hears about the picker.
        @objc protocol PickerDelegate: AnyObject {
            @objc optional func pickerDidCancel(_ picker: Picker)
            @objc optional func height(for picker: Picker) -> CGFloat
        }

        @objc protocol Plain {
            func ping()
        }

        final class Picker: UIView {
            weak var delegate: PickerDelegate?
            @IBOutlet weak var other: Plain?
            func update() -> CGFloat {
                delegate?.pickerDidCancel?(self)
                return delegate?.height?(for: self) ?? 44
            }
        }
        """)
        #expect(result.migrated == """
        import UIKit

        /// Hears about the picker.
        #if _runtime(_ObjC)
        @objc protocol PickerDelegate: AnyObject {
            @objc optional func pickerDidCancel(_ picker: Picker)
            @objc optional func height(for picker: Picker) -> CGFloat
        }
        #else
        protocol PickerDelegate: AnyObject {
            func pickerDidCancel(_ picker: Picker)
            func height(for picker: Picker) throws -> CGFloat
        }

        // Stand in for the protocol's optional requirements, which Swift without Objective-C doesn't have.
        extension PickerDelegate {
            func pickerDidCancel(_ picker: Picker) {}
            func height(for picker: Picker) throws -> CGFloat { throw CocoaError(.featureUnsupported) }
        }
        #endif

        #if _runtime(_ObjC)
        @objc
        #endif
        protocol Plain: AnyObject {
            func ping()
        }

        final class Picker: UIView {
            weak var delegate: PickerDelegate?
            #if _runtime(_ObjC)
            @IBOutlet
            #endif
            weak var other: Plain?
            func update() -> CGFloat {
                #if _runtime(_ObjC)
                delegate?.pickerDidCancel?(self)
                #else
                delegate?.pickerDidCancel(self)
                #endif
                #if _runtime(_ObjC)
                return delegate?.height?(for: self) ?? 44
                #else
                return (try? delegate?.height(for: self)) ?? 44
                #endif
            }
        }
        """)
    }

    @Test func aSuperclassDefaultHidingASubclassMethodIsReported() {
        let results = migrate([
            "P.swift": """
            import UIKit
            @objc protocol Listener: NSObjectProtocol {
                @objc optional func heard()
            }
            class Base: NSObject, Listener {}
            class Derived: Base {
                func heard() {}
            }
            """,
        ])
        #expect(results["P.swift"]!.findings.map(\.kind) == [.shadowedOptionalRequirement])
        #expect(results["P.swift"]!.migrated.contains("protocol Listener: NSObjectProtocol {"))
    }
}

struct DeclarationTests {
    @Test func dynamicPropertiesAnnounceTheirChanges() {
        let result = migrate("""
        import UIKit
        final class Model: NSObject {
            @objc dynamic var count = 0
            @objc dynamic var name: String = "" {
                willSet { print(newValue) }
            }
            @objc dynamic var flag = false {
                didSet { print(oldValue) }
            }
            @objc dynamic var total: Int { count * 2 }
        }
        """, mode: .android)
        #expect(result.migrated == """
        import UIKit
        final class Model: NSObject {
            dynamic var count = 0 {
                didSet {
                    KeyValueObservers.didChange(self, key: "count", from: oldValue, to: count)
                }
            }
            dynamic var name: String = "" {
                willSet { print(newValue) }
                didSet {
                    KeyValueObservers.didChange(self, key: "name", from: oldValue, to: name)
                }
            }
            dynamic var flag = false {
                didSet {
                    KeyValueObservers.didChange(self, key: "flag", from: oldValue, to: flag)
                    print(oldValue)
                }
            }
            dynamic var total: Int { count * 2 }
        }
        """)
        #expect(result.findings.map(\.kind) == [.dynamicKVO])
    }

    @Test func outletsAreRewrittenAsIBCodegenExpects() {
        let source = """
        import UIKit
        final class Card: UIView {
            @IBOutlet private weak var title: UILabel!
            @IBAction func done() {}
        }
        """
        #expect(migrate(source).migrated == """
        import UIKit
        final class Card: UIView {
            #if _runtime(_ObjC)
            @IBOutlet
            #endif
            weak var title: UILabel!
            #if _runtime(_ObjC)
            @IBAction
            #endif
            func done() {}
        }
        """)
        #expect(migrate(source, mode: .android).migrated == """
        import UIKit
        final class Card: UIView {
            weak var title: UILabel!
            func done() {}
        }
        """)
    }

    @Test func actionsWithOneArgumentStay() {
        // Swift accepts `@IBAction` on a method with one argument without the ObjC runtime, and rejects it on
        // others ("@IBAction methods must have 1 argument").
        let source = """
        import UIKit
        final class Card: UIView {
            @IBAction func tapped(_ sender: UIButton) {}
            @IBAction func done() {}
            @IBAction func moved(_ sender: UIButton, forEvent event: UIEvent) {}
        }
        """
        let shared = migrate(source)
        #expect(shared.migrated == """
        import UIKit
        final class Card: UIView {
            @IBAction func tapped(_ sender: UIButton) {}
            #if _runtime(_ObjC)
            @IBAction
            #endif
            func done() {}
            #if _runtime(_ObjC)
            @IBAction
            #endif
            func moved(_ sender: UIButton, forEvent event: UIEvent) {}
        }
        """)
        #expect(shared.changes[.action] == 2)
        let android = migrate(source, mode: .android)
        #expect(android.migrated == """
        import UIKit
        final class Card: UIView {
            @IBAction func tapped(_ sender: UIButton) {}
            func done() {}
            func moved(_ sender: UIButton, forEvent event: UIEvent) {}
        }
        """)
        #expect(android.changes[.action] == 2)
        // A file whose only actions take one argument doesn't change.
        let single = """
        import UIKit
        final class Card: UIView {
            @IBAction func tapped(_ sender: UIButton) {}
        }
        """
        #expect(!migrate(single).changed)
        #expect(!migrate(single, mode: .android).changed)
    }

    @Test func actionsWithOneArgumentCanStillBeSelected() {
        // `@IBAction` makes a method one `#selector` can name, so its class becomes a selector target.
        let source = """
        import UIKit
        final class Card: UIView {
            let button = UIButton()
            func setUp() {
                button.addTarget(self, action: #selector(tapped(_:)), for: .touchUpInside)
            }
            @IBAction func tapped(_ sender: UIButton) {}
        }
        """
        #expect(migrate(source, mode: .android, preconcurrency: false).migrated == """
        import UIKit
        import ObjectiveC
        @SelectorTarget
        final class Card: UIView {
            let button = UIButton()
            func setUp() {
                button.addTarget(self, action: #Selector(tapped(_:)), for: .touchUpInside)
            }
            @IBAction func tapped(_ sender: UIButton) {}
        }
        """)
        let shared = migrate(source).migrated
        #expect(shared.contains("""
            #if !_runtime(_ObjC)
            @SelectorTarget(preconcurrency: true)
            #endif
            final class Card: UIView {
            """))
        #expect(shared.contains("    @IBAction func tapped(_ sender: UIButton) {}\n"))
        #expect(shared.contains("button.addTarget(self, action: #Selector(tapped(_:)), for: .touchUpInside)"))
    }

    @Test func runtimeCallsAreReported() {
        let result = migrate("""
        import UIKit
        extension UIView {
            static func swap() {
                let a = class_getInstanceMethod(UIView.self, #selector(UIView.layoutSubviews))
                let type: AnyClass? = NSClassFromString("Thing")
                let block: @convention(block) () -> Void = {}
                let value = perform(Selector(("x")))?.takeUnretainedValue()
            }
        }
        """, mode: .android)
        #expect(result.findings.map(\.kind) == [.swizzle, .introspection, .runtimeFeature, .performResult])
    }
}

struct ReviewFixTests {
    @Test func methodsWithNamesOfTheirOwnAreNamedAtTheCall() {
        let results = migrate([
            "Clock.swift": """
            import Foundation
            final class Clock: NSObject {
                @objc(refreshNow:) func reload(reason: Timer) {}
                func start() {
                    _ = Timer.scheduledTimer(timeInterval: 1, target: self, selector: #selector(reload(reason:)), userInfo: nil, repeats: true)
                    NotificationCenter.default.addObserver(self, selector: #selector(stop), name: .init("stop"), object: nil)
                }
            }
            extension Clock {
                @objc(halt) func stop() {}
            }
            """,
        ])
        let clock = results["Clock.swift"]!.migrated
        // iOS's `#selector` gives "refreshNow:", so Android names it so too, as `@SelectorTarget` registers it.
        #expect(clock.contains("""
                #else
                _ = Timer.scheduledTimer(timeInterval: 1, target: self, selector: Selector("refreshNow:"), userInfo: nil, repeats: true)
                #endif
        """))
        #expect(clock.contains("""
                NotificationCenter.default.addObserver(self, selector: Selector("halt"), name: .init("stop"), object: nil)
        """))
        #expect(clock.contains("@SelectorName(\"halt\") private func _forwardSelector_stop() { stop() }"))
        let android = migrate(["Clock.swift": results["Clock.swift"]!.original], mode: .android)["Clock.swift"]!.migrated
        #expect(android.contains("selector: Selector(\"refreshNow:\")"))
        #expect(android.contains("@SelectorName(\"refreshNow:\")\n    func reload(reason: Timer) {}"))
    }

    @Test func objcInAnIfAmongAttributesIsKeptForIOS() {
        let source = """
        import Foundation
        final class Probe: NSObject {
            #if DEBUG
            @objc
            #endif
            func inspect() {}
            #if os(iOS)
            @objc
            #endif
            @discardableResult func load() -> Int { 0 }
        }
        """
        let shared = migrate(source)
        #expect(shared.migrated.contains("""
            #if DEBUG
            #if _runtime(_ObjC)
            @objc
            #endif
            #endif
            func inspect() {}
            #if os(iOS)
            @objc
            #endif
            @discardableResult func load() -> Int { 0 }
        """))
        #expect(shared.changes[.objcAttribute] == 1)
        let android = migrate(source, mode: .android)
        #expect(android.migrated.contains("""
        final class Probe: NSObject {
            func inspect() {}
            #if os(iOS)
            @objc
            #endif
            @discardableResult func load() -> Int { 0 }
        """))
    }

    @Test func aClosurePropertyIsNotAnOptionalRequirement() {
        let result = migrate("""
        import Foundation
        @objc protocol StepDelegate: AnyObject {
            @objc optional func finished(_ value: Int)
        }
        final class Worker {
            var finished: ((Int) -> Void)?
        }
        final class Runner: NSObject {
            var worker: Worker?
            weak var delegate: StepDelegate?
            func go(other: Worker) {
                worker?.finished?(3)
                delegate?.finished?(4)
                other.finished?(5)
            }
        }
        """, mode: .android)
        #expect(result.migrated.contains("worker?.finished?(3)"))
        #expect(result.migrated.contains("delegate?.finished(4)"))
        // A receiver whose type isn't known is left, and reported.
        #expect(result.migrated.contains("other.finished?(5)"))
        #expect(result.findings.map(\.kind) == [.optionalRequirement])
        #expect(result.findings.first?.line == 14)
    }

    @Test func implicitlyObjCMethodsAreTargets() {
        let result = migrate("""
        import UIKit
        @objc protocol Pinging: AnyObject {
            func ping(_ sender: Any?)
        }
        final class Host: UIViewController, Pinging {
            func ping(_ sender: Any?) {}
            override func viewDidLoad() {
                super.viewDidLoad()
                let button = UIButton()
                button.addTarget(self, action: #selector(ping(_:)), for: .touchUpInside)
                button.addTarget(self, action: #selector(missing), for: .touchUpInside)
            }
        }
        """, mode: .android, preconcurrency: false)
        #expect(result.migrated.contains("@SelectorTarget\nfinal class Host"))
        #expect(result.findings.map(\.kind) == [.selector])
        #expect(result.findings.first?.line == 11)
    }

    @Test func aDiffNearTheEndOfAFileApplies() {
        let original = "import UIKit\nfinal class A: NSObject {\n    @objc func f() {}\n}\n"
        let result = migrate(original, mode: .android)
        #expect(result.unifiedDiff() == """
        --- a/A.swift
        +++ b/A.swift
        @@ -1,4 +1,4 @@
         import UIKit
         final class A: NSObject {
        -    @objc func f() {}
        +    func f() {}
         }

        """)
        let unterminated = migrate("final class A: NSObject {\n    @objc func f() {}\n}", mode: .android)
        #expect(unterminated.unifiedDiff() == """
        --- a/A.swift
        +++ b/A.swift
        @@ -1,3 +1,3 @@
         final class A: NSObject {
        -    @objc func f() {}
        +    func f() {}
         }
        \\ No newline at end of file

        """)
    }

    @Test func aSecondRunReportsTheSame() {
        let sources = [
            "P.swift": """
            import UIKit
            @objc protocol Source: AnyObject {
                @objc optional var title: String { get }
                @objc optional func count() throws -> Int
            }
            final class View: UIView {
                @objc func tap() {}
                func wire() { addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tap))) }
            }
            """,
        ]
        let first = migrate(sources)
        let second = migrate(first.mapValues(\.migrated))
        #expect(first["P.swift"]!.findings.map(\.kind) == [.optionalRequirement, .optionalRequirement])
        #expect(second["P.swift"]!.findings.map(\.kind) == first["P.swift"]!.findings.map(\.kind))
    }

    @Test func oneLineAccessorsGetALineEach() {
        let result = migrate("""
        import Foundation
        final class Model: NSObject {
            @objc dynamic var name = "a" { willSet { print(newValue) } }
            func wire(_ timer: Timer) { _ = Timer(timeInterval: 1, target: self, selector: #selector(tick), userInfo: nil, repeats: false) }
            @objc func tick() {}
        }
        """)
        #expect(result.migrated.contains("""
            dynamic var name = "a" {
                willSet { print(newValue) }
                didSet {
        """))
        #expect(!result.migrated.split(separator: "\n").contains { $0.last == " " })
    }
}

/// Declarations the migration makes more visible, for the code IBCodegen generates or for `@SelectorTarget`'s
/// extension, must not be written more visible than the `private` or `fileprivate` extension they're in: Swift
/// warns that the modifier conflicts with the extension's access (or is redundant), which builds that treat
/// warnings as errors reject, on iOS as on Android.
struct AccessTests {
    static let actions = """
    import UIKit
    final class Panel: UIView {}
    private extension Panel {
        func helper() {}

        @IBAction func tapped(_ sender: UIButton) {}

        /// Held down.
        @IBAction private func held(_ sender: UIButton) {}
        @IBAction func done() {}
    }
    fileprivate extension Panel {
        @IBAction func only(_ sender: Any) {}
        @IBInspectable var corner: Double {
            get { 0 }
            set {}
        }
    }
    """

    @Test func actionsInAPrivateExtensionMoveToAPlainOneInSharedCode() {
        let result = migrate(Self.actions)
        #expect(result.migrated == """
        import UIKit
        final class Panel: UIView {}
        private extension Panel {
            func helper() {}
        }

        extension Panel {
            @IBAction func tapped(_ sender: UIButton) {}

            /// Held down.
            @IBAction func held(_ sender: UIButton) {}

            #if _runtime(_ObjC)
            @IBAction
            #endif
            func done() {}
        }
        extension Panel {
            @IBAction func only(_ sender: Any) {}
            @IBInspectable var corner: Double {
                get { 0 }
                set {}
            }
        }
        """)
        #expect(!result.migrated.contains("internal"))
        #expect(result.changes[.madeInternal] == 5)
        #expect(result.changes[.action] == 1)
    }

    @Test func actionsInAPrivateExtensionMoveToAPlainOneInAnAndroidCopy() {
        let result = migrate(Self.actions, mode: .android)
        #expect(result.migrated == """
        import UIKit
        final class Panel: UIView {}
        private extension Panel {
            func helper() {}
        }

        extension Panel {
            @IBAction func tapped(_ sender: UIButton) {}

            /// Held down.
            @IBAction func held(_ sender: UIButton) {}

            func done() {}
        }
        extension Panel {
            @IBAction func only(_ sender: Any) {}
            @IBInspectable var corner: Double {
                get { 0 }
                set {}
            }
        }
        """)
        #expect(!result.migrated.contains("internal"))
    }

    @Test func membersOfAPrivateTypeStayWithoutAModifier() {
        // A member of a private type may be written more visible than its type without a warning, but the rewrite
        // writes none: it only drops the member's own `private`.
        let source = """
        import UIKit
        final class Screen: UIViewController {
            private final class Header: UIView {
                @IBOutlet private weak var title: UILabel!
                @IBInspectable private var inset: Double = 0
                @IBAction private func close(_ sender: Any) {}
            }
        }
        """
        for mode in MigrationMode.allCases {
            let migrated = migrate(source, mode: mode).migrated
            #expect(migrated.contains("    private final class Header: UIView {\n"))
            #expect(migrated.contains("        weak var title: UILabel!\n"))
            #expect(migrated.contains("        @IBInspectable var inset: Double = 0\n"))
            #expect(migrated.contains("        @IBAction func close(_ sender: Any) {}\n"))
            #expect(!migrated.contains("internal"))
        }
    }

    @Test func aPrivateTargetInAPrivateExtensionLosesItsModifier() {
        // `fileprivate` there would be redundant, as the extension's members are already file-private.
        let source = """
        import UIKit
        final class Rating: UIView {}
        private extension Rating {
            private final class Star: UIControl {
                func setUp() { addTarget(self, action: #selector(tapped), for: .touchUpInside) }
                @objc func tapped() {}
            }
        }
        fileprivate extension Rating {
            private final class Bar: UIControl {
                func setUp() { addTarget(self, action: #selector(tapped), for: .touchUpInside) }
                @objc func tapped() {}
            }
        }
        """
        let android = migrate(source, mode: .android, preconcurrency: false)
        #expect(android.migrated.contains("""
        private extension Rating {
            @SelectorTarget
            final class Star: UIControl {
        """))
        #expect(android.migrated.contains("""
        fileprivate extension Rating {
            @SelectorTarget
            final class Bar: UIControl {
        """))
        #expect(android.changes[.widenedAccess] == 2)
        let shared = migrate(source).migrated
        #expect(shared.contains("""
        private extension Rating {
            #if !_runtime(_ObjC)
            @SelectorTarget(preconcurrency: true)
            #endif
            final class Star: UIControl {
        """))
        for migrated in [android.migrated, shared] {
            #expect(!migrated.contains("fileprivate final class"))
            #expect(!migrated.contains("private final class"))
        }
    }

    /// The rewritten code type-checks with warnings as errors, with the compiler that runs the tests.
    @Test(.enabled(if: Compiler.command != nil)) func migratedPrivateExtensionsCompileWithoutWarnings() throws {
        let source = """
        #if _runtime(_ObjC)
        import Foundation
        class UIView: NSObject {}
        #else
        class UIView {}
        #endif
        final class UIButton: UIView {}
        final class UILabel: UIView {}
        """ + "\n" + Self.actions.replacingOccurrences(of: "import UIKit\n", with: "") + """

        final class Screen {
            private final class Header: UIView {
                @IBOutlet private weak var title: UILabel!
                @IBAction private func close(_ sender: Any) {}
            }
        }
        """
        // What the rewrite wrote before fails.
        let before = try Compiler.typecheck("""
            class UIView {}
            final class Panel: UIView {}
            private extension Panel {
                @IBAction internal func tapped(_ sender: UIView) {}
            }
            """)
        #expect(before?.contains("'internal' modifier conflicts with extension's default access") == true)
        for mode in MigrationMode.allCases {
            let migrated = migrate(source, mode: mode).migrated
            #expect(try Compiler.typecheck(migrated) == nil, "\(mode)")
        }
    }
}

/// The Swift compiler, to type-check rewritten code: for the iOS simulator on a Mac (whose own compiler holds
/// `@IBAction` to AppKit's one argument), else the one on the path.
enum Compiler {
    static let command: [String]? = {
        #if canImport(Darwin)
        #if arch(arm64)
        let target = "arm64-apple-ios15.0-simulator"
        #else
        let target = "x86_64-apple-ios15.0-simulator"
        #endif
        let xcrun = ["/usr/bin/xcrun", "--sdk", "iphonesimulator"]
        guard (try? run(xcrun + ["--show-sdk-path"]))?.status == 0 else { return nil }
        return xcrun + ["swiftc", "-target", target]
        #else
        for directory in (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":") {
            let candidate = String(directory) + "/swiftc"
            if FileManager.default.isExecutableFile(atPath: candidate) { return [candidate] }
        }
        return nil
        #endif
    }()

    static func run(_ command: [String]) throws -> (status: Int32, output: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: command[0])
        process.arguments = Array(command.dropFirst())
        let output = Pipe()
        process.standardOutput = output
        process.standardError = output
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self))
    }

    /// Nil when `source` type-checks with warnings as errors, else what the compiler printed.
    static func typecheck(_ source: String) throws -> String? {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("objc-migrate-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("A.swift")
        try source.write(to: file, atomically: true, encoding: .utf8)
        let (status, output) = try run(command! + ["-typecheck", "-warnings-as-errors", "-swift-version", "5", file.path])
        return status == 0 ? nil : output
    }
}

struct RuntimeConditionTests {
    /// `canImport(ObjectiveC)` is true on Android too, where AndroidKit has a module of that name, so conditions
    /// on it become `_runtime(_ObjC)`, and the migration then reads them as Apple-only.
    @Test func canImportObjectiveCBecomesARuntimeCondition() {
        let source = """
        import UIKit

        final class Clock: UIView {
            #if canImport(ObjectiveC)
            @objc func tick() {}
            #else
            func tick() {}
            #endif
            #if DEBUG && !canImport(ObjectiveC)
            func trace() {}
            #elseif canImport(ObjectiveC)
            func swizzle() {}
            #endif
        }
        """
        for mode in MigrationMode.allCases {
            let result = migrate(source, mode: mode)
            #expect(!result.migrated.contains("canImport(ObjectiveC)"))
            #expect(result.migrated.contains("    #if _runtime(_ObjC)\n    @objc func tick() {}\n    #else\n"))
            #expect(result.migrated.contains("    #if DEBUG && !_runtime(_ObjC)\n    func trace() {}\n    #elseif _runtime(_ObjC)\n"))
            #expect(result.changes[.runtimeCondition] == 3)
            // The `@objc` was already Apple-only: nothing else changes.
            #expect(result.changes[.objcAttribute] == nil)
        }
    }

    /// An `#if canImport(ObjectiveC)` that only imports the module is left alone: Android has the module too.
    @Test func anImportOfObjectiveCStaysAsItIs() {
        let source = """
        import UIKit
        #if canImport(ObjectiveC)
        import ObjectiveC
        #endif

        final class Box {}
        """
        let result = migrate(source)
        #expect(result.migrated == source)
        #expect(result.changes.isEmpty)
    }
}

struct QualifiedNameTests {
    /// A class already marked `@ObjectiveC.SelectorTarget`, with the module's name, isn't marked again.
    @Test func aTargetNamedWithItsModuleIsntMarkedAgain() {
        let source = """
        import UIKit
        import ObjectiveC
        @ObjectiveC.SelectorTarget
        final class Clock: UIView {
            func start() { addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tick))) }
            @objc func tick() {}
        }
        """
        for mode in MigrationMode.allCases {
            let result = migrate(source, mode: mode)
            #expect(!result.migrated.contains("@SelectorTarget"))
            #expect(result.migrated.contains("@ObjectiveC.SelectorTarget\nfinal class Clock"))
            #expect(result.changes[.selectorTarget] == nil)
        }
    }
}

private final class Marker {}

/// The built `objc-migrate`, run as a command.
struct CommandTests {
    static let tool: URL? = {
        // Next to the test runner on Linux, and to the test bundle on a Mac.
        let directories = [
            Bundle.main.bundleURL, URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent(),
            Bundle(for: Marker.self).bundleURL.deletingLastPathComponent(),
        ]
        return directories.map { $0.appendingPathComponent("objc-migrate") }
            .first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }()

    /// Runs the tool on `source`, with `arguments` before the file, and gives the file afterwards.
    static func run(_ arguments: [String], on source: String) throws -> (status: Int32, text: String) {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("objc-migrate-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("A.swift")
        try source.write(to: file, atomically: true, encoding: .utf8)
        let process = Process()
        process.executableURL = tool
        process.arguments = arguments + [file.path]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        return (process.terminationStatus, try String(contentsOf: file, encoding: .utf8))
    }

    static let source = """
    import UIKit
    final class Card: UIView {
        func setUp() { addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped))) }
        @objc func tapped() {}
    }
    """

    @Test(.enabled(if: tool != nil)) func noImportsLeavesTheImportToTheTarget() throws {
        for mode in ["shared", "android"] {
            let without = try Self.run(["--mode", mode, "--no-imports"], on: Self.source)
            #expect(without.status == 0)
            #expect(without.text.contains("#Selector(tapped)"))
            #expect(!without.text.contains("import ObjectiveC"))
            let with = try Self.run(["--mode", mode], on: Self.source)
            #expect(with.text.contains("import ObjectiveC"))
        }
    }
}

/// iOS makes app and scene delegates with `init()`; Android's UIKit can only call their `init(coder:)`.
struct DelegateInitializerTests {
    let source = """
    import UIKit

    @main
    class AppDelegate: UIResponder, UIApplicationDelegate {
        var window: UIWindow?
        let store: Store

        override init() {
            store = Store()
            super.init()
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }
    }
    """

    @Test func anAppDelegatesOwnInitRunsOnAndroid() {
        let result = migrate(source, mode: .android)
        #expect(result.migrated == """
        import UIKit

        @main
        class AppDelegate: UIResponder, UIApplicationDelegate {
            var window: UIWindow?
            let store: Store

            override init() {
                store = Store()
                super.init()
            }

            required convenience init?(coder: NSCoder) { self.init() }
        }
        """)
        #expect(result.changes[.delegateInitializer] == 1)
    }

    @Test func sharedCodeKeepsTheCoderInitializerForIOS() {
        #expect(migrate(source).migrated == """
        import UIKit

        @main
        class AppDelegate: UIResponder, UIApplicationDelegate {
            var window: UIWindow?
            let store: Store

            override init() {
                store = Store()
                super.init()
            }

            #if _runtime(_ObjC)
            required init?(coder: NSCoder) {
                fatalError("init(coder:) has not been implemented")
            }
            #else
            required convenience init?(coder: NSCoder) { self.init() }
            #endif
        }
        """)
    }

    @Test func aSceneDelegateIsMadeTheSameWay() {
        let result = migrate("""
        final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
            override init() { super.init() }
            required init?(coder: NSCoder) { super.init(coder: coder) }
        }
        """, mode: .android)
        #expect(result.migrated.contains("required convenience init?(coder: NSCoder) { self.init() }"))
    }

    @Test func otherClassesAndDelegatesWithoutAnInitAreLeftAlone() {
        let others = """
        class Panel: UIView {
            override init() { super.init(frame: .zero) }
            required init?(coder: NSCoder) { fatalError() }
        }

        class AppDelegate: UIResponder, UIApplicationDelegate {
            init(store: Int) { super.init() }
            required init?(coder: NSCoder) { fatalError() }
        }
        """
        #expect(migrate(others, mode: .android).migrated == others)
    }
}
