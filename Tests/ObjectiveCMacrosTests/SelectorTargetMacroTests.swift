// Expansion tests for `@SelectorTarget`: which declarations become dispatchable, how the sender is cast, and how a
// subclass chains to its superclass.
import ObjectiveCMacrosCore
import SwiftSyntax
import SwiftSyntaxMacroExpansion
import SwiftSyntaxMacros
import SwiftSyntaxMacrosTestSupport
import XCTest

final class SelectorTargetMacroTests: XCTestCase {
    /// A root class: the compiler lists both protocols as missing.
    let rootSpecs: [String: MacroSpec] = [
        "SelectorTarget": MacroSpec(type: SelectorTargetMacro.self, conformances: ["SelectorPerforming", "SelectorResponding"]),
        "SelectorName": MacroSpec(type: SelectorNameMacro.self),
    ]
    /// A subclass of a selector target: nothing is missing.
    let subclassSpecs: [String: MacroSpec] = [
        "SelectorTarget": MacroSpec(type: SelectorTargetMacro.self, conformances: []),
        "SelectorName": MacroSpec(type: SelectorNameMacro.self),
    ]

    func testRootClass() {
        assertMacroExpansion(
            """
            @SelectorTarget
            class Screen {
                func close() {}
                func handleTap(_ recognizer: TapRecognizer) {}
                func refresh(_ sender: Any?) {}
                func share(_ sender: Any) {}
                func pick(_ item: Item?) {}
                func move(to point: Point) {}
            }
            """,
            expandedSource: """
            class Screen {
                func close() {}
                func handleTap(_ recognizer: TapRecognizer) {}
                func refresh(_ sender: Any?) {}
                func share(_ sender: Any) {}
                func pick(_ item: Item?) {}
                func move(to point: Point) {}

                /// Runs the method or setter `selector` names, with `sender` as its argument (written by @SelectorTarget).
                func perform(_ selector: Selector, with sender: Any?) {
                    switch selector.name {
                    case "close":
                        self.close()
                    case "handleTap:", "handleTap":
                        if let argument = ObjectiveC._selectorArgument(sender) as (TapRecognizer)? {
                            self.handleTap(argument)
                        } else {
                            ObjectiveC._selectorArgumentMismatch(selector, sender: sender, target: self)
                        }
                    case "refresh:", "refresh":
                        self.refresh(sender)
                    case "share:", "share":
                        self.share(ObjectiveC._selectorAnyArgument(sender))
                    case "pick:", "pick":
                        if let argument = ObjectiveC._selectorArgument(sender) as (Item)?? {
                            self.pick(argument)
                        } else {
                            ObjectiveC._selectorArgumentMismatch(selector, sender: sender, target: self)
                        }
                    case "moveTo:", "move":
                        if let argument = ObjectiveC._selectorArgument(sender) as (Point)? {
                            self.move(to: argument)
                        } else {
                            ObjectiveC._selectorArgumentMismatch(selector, sender: sender, target: self)
                        }
                    default:
                        ObjectiveC._selectorNotRecognized(selector, sender: sender, target: self)
                    }
                }

                /// Whether `perform(_:with:)` handles `selector` (written by @SelectorTarget).
                func responds(to selector: Selector) -> Bool {
                    switch selector.name {
                    case "close":
                        return true
                    case "handleTap:", "handleTap":
                        return true
                    case "refresh:", "refresh":
                        return true
                    case "share:", "share":
                        return true
                    case "pick:", "pick":
                        return true
                    case "moveTo:", "move":
                        return true
                    default:
                        return UIKitFoundationShims._objectResponds(self, to: selector)
                    }
                }
            }

            extension Screen: SelectorPerforming, SelectorResponding {
            }
            """,
            macroSpecs: rootSpecs
        )
    }

    func testSubclassOverridesAndChains() {
        assertMacroExpansion(
            """
            @SelectorTarget
            open class Detail: Screen {
                func done() {}
            }
            """,
            expandedSource: """
            open class Detail: Screen {
                func done() {}

                /// Runs the method or setter `selector` names, with `sender` as its argument (written by @SelectorTarget).
                open override func perform(_ selector: Selector, with sender: Any?) {
                    switch selector.name {
                    case "done":
                        self.done()
                    default:
                        super.perform(selector, with: sender)
                    }
                }

                /// Whether `perform(_:with:)` handles `selector` (written by @SelectorTarget).
                open override func responds(to selector: Selector) -> Bool {
                    switch selector.name {
                    case "done":
                        return true
                    default:
                        return super.responds(to: selector)
                    }
                }
            }
            """,
            macroSpecs: subclassSpecs
        )
    }

    func testSubclassAliasesYieldToTheSuperclass() {
        // The superclass may have a method whose full name is the alias ("refresh" for its refresh()).
        assertMacroExpansion(
            """
            @SelectorTarget
            class Detail: Screen {
                func refresh(_ sender: Any?) {}
            }
            """,
            expandedSource: """
            class Detail: Screen {
                func refresh(_ sender: Any?) {}

                /// Runs the method or setter `selector` names, with `sender` as its argument (written by @SelectorTarget).
                override func perform(_ selector: Selector, with sender: Any?) {
                    switch selector.name {
                    case "refresh:":
                        self.refresh(sender)
                    case "refresh" where !super.responds(to: selector):
                        self.refresh(sender)
                    default:
                        super.perform(selector, with: sender)
                    }
                }

                /// Whether `perform(_:with:)` handles `selector` (written by @SelectorTarget).
                override func responds(to selector: Selector) -> Bool {
                    switch selector.name {
                    case "refresh:":
                        return true
                    case "refresh" where !super.responds(to: selector):
                        return true
                    default:
                        return super.responds(to: selector)
                    }
                }
            }
            """,
            macroSpecs: subclassSpecs
        )
    }

    func testUncallableShapesAreLeftOutAndMainActorMembersIsolated() {
        assertMacroExpansion(
            """
            @SelectorTarget
            class Screen {
                func draw(_ shape: some Shape) {}
                func fill(_ sender: Any?, with shape: (some Shape)?) {}
                var area: Int { get throws { 0 } }
                var volume: Int { get async { 0 } }
                var count = 0
                @available(*, unavailable) func old() {}
                @SelectorName("legacyLoad") func load() async {}
                @SelectorName("tap:forEvent:") func tap(_ sender: Control, forEvent event: Event) {}
                @MainActor func refresh() {}
                @MainActor func show(_ item: Item) {}
                @MainActor var title: String = ""
            }
            """,
            expandedSource: """
            class Screen {
                func draw(_ shape: some Shape) {}
                func fill(_ sender: Any?, with shape: (some Shape)?) {}
                var area: Int { get throws { 0 } }
                var volume: Int { get async { 0 } }
                var count = 0
                @available(*, unavailable) func old() {}
                func load() async {}
                func tap(_ sender: Control, forEvent event: Event) {}
                @MainActor func refresh() {}
                @MainActor func show(_ item: Item) {}
                @MainActor var title: String = ""

                /// Runs the method or setter `selector` names, with `sender` as its argument (written by @SelectorTarget).
                func perform(_ selector: Selector, with sender: Any?) {
                    switch selector.name {
                    case "refresh":
                        ObjectiveC._selectorOnMainActor(self, ()) { target, _ in
                            target.refresh()
                        }
                    case "show:", "show":
                        if let argument = ObjectiveC._selectorArgument(sender) as (Item)? {
                            ObjectiveC._selectorOnMainActor(self, argument) { target, argument in
                                target.show(argument)
                            }
                        } else {
                            ObjectiveC._selectorArgumentMismatch(selector, sender: sender, target: self)
                        }
                    case "title":
                        ObjectiveC._selectorOnMainActor(self, ()) { target, _ in
                            _ = target.title
                        }
                    case "setTitle:":
                        if let argument = ObjectiveC._selectorArgument(sender) as (String)? {
                            ObjectiveC._selectorOnMainActor(self, argument) { target, argument in
                                target.title = argument
                            }
                        } else {
                            ObjectiveC._selectorArgumentMismatch(selector, sender: sender, target: self)
                        }
                    default:
                        ObjectiveC._selectorNotRecognized(selector, sender: sender, target: self)
                    }
                }

                /// Whether `perform(_:with:)` handles `selector` (written by @SelectorTarget).
                func responds(to selector: Selector) -> Bool {
                    switch selector.name {
                    case "refresh":
                        return true
                    case "show:", "show":
                        return true
                    case "title":
                        return true
                    case "setTitle:":
                        return true
                    default:
                        return UIKitFoundationShims._objectResponds(self, to: selector)
                    }
                }
            }

            extension Screen: SelectorPerforming, SelectorResponding {
            }
            """,
            diagnostics: [
                DiagnosticSpec(
                    message: "@SelectorTarget can't perform legacyLoad: it's async; it won't answer to its selector",
                    line: 9, column: 38, severity: .warning
                ),
                DiagnosticSpec(
                    message: "@SelectorTarget can't perform tap:forEvent:: a parameter after the first is neither optional nor defaulted; it won't answer to its selector",
                    line: 10, column: 41, severity: .warning
                ),
            ],
            macroSpecs: rootSpecs
        )
        // A main-actor class calls them directly.
        assertMacroExpansion(
            """
            @MainActor @SelectorTarget
            class Panel {
                @MainActor func refresh() {}
            }
            """,
            expandedSource: """
            @MainActor
            class Panel {
                @MainActor func refresh() {}

                /// Runs the method or setter `selector` names, with `sender` as its argument (written by @SelectorTarget).
                func perform(_ selector: Selector, with sender: Any?) {
                    switch selector.name {
                    case "refresh":
                        self.refresh()
                    default:
                        ObjectiveC._selectorNotRecognized(selector, sender: sender, target: self)
                    }
                }

                /// Whether `perform(_:with:)` handles `selector` (written by @SelectorTarget).
                func responds(to selector: Selector) -> Bool {
                    switch selector.name {
                    case "refresh":
                        return true
                    default:
                        return UIKitFoundationShims._objectResponds(self, to: selector)
                    }
                }
            }

            extension Panel: SelectorPerforming, SelectorResponding {
            }
            """,
            macroSpecs: rootSpecs
        )
    }

    func testDeclaredConformanceMakesARoot() {
        // In the Swift 6 language mode a main-actor class declares the conformance itself, as @preconcurrency.
        assertMacroExpansion(
            """
            @SelectorTarget
            public final class Panel: Base, @preconcurrency SelectorResponding {
                func done() {}
            }
            """,
            expandedSource: """
            public final class Panel: Base, @preconcurrency SelectorResponding {
                func done() {}

                /// Runs the method or setter `selector` names, with `sender` as its argument (written by @SelectorTarget).
                public func perform(_ selector: Selector, with sender: Any?) {
                    switch selector.name {
                    case "done":
                        self.done()
                    default:
                        ObjectiveC._selectorNotRecognized(selector, sender: sender, target: self)
                    }
                }

                /// Whether `perform(_:with:)` handles `selector` (written by @SelectorTarget).
                public func responds(to selector: Selector) -> Bool {
                    switch selector.name {
                    case "done":
                        return true
                    default:
                        return UIKitFoundationShims._objectResponds(self, to: selector)
                    }
                }
            }

            extension Panel: @preconcurrency SelectorPerforming {
            }
            """,
            macroSpecs: [
                "SelectorTarget": MacroSpec(type: SelectorTargetMacro.self, conformances: ["SelectorPerforming"]),
            ]
        )
    }

    func testNamesFromSharedCodeAndForwardersAndPreconcurrency() {
        // What ObjCMigrate writes in code shared with iOS: `@objc(name:)` kept for iOS inside `#if`, a forwarder to
        // a method declared in an extension, and the conformances made `@preconcurrency` by the argument.
        assertMacroExpansion(
            """
            @SelectorTarget(preconcurrency: true)
            final class Panel: Base {
                #if _runtime(_ObjC)
                @objc(legacyTap:)
                #endif
                func tapped(_ sender: Any?) {}
                @SelectorName(sameAs: "load(data:)") func _forwardLoad(_ data: Data?) { load(data: data) }
            }
            """,
            expandedSource: """
            final class Panel: Base {
                #if _runtime(_ObjC)
                @objc(legacyTap:)
                #endif
                func tapped(_ sender: Any?) {}
                func _forwardLoad(_ data: Data?) { load(data: data) }

                /// Runs the method or setter `selector` names, with `sender` as its argument (written by @SelectorTarget).
                func perform(_ selector: Selector, with sender: Any?) {
                    switch selector.name {
                    case "legacyTap:":
                        self.tapped(sender)
                    case "loadWithData:", "load":
                        if let argument = ObjectiveC._selectorArgument(sender) as (Data)?? {
                            self._forwardLoad(argument)
                        } else {
                            ObjectiveC._selectorArgumentMismatch(selector, sender: sender, target: self)
                        }
                    default:
                        ObjectiveC._selectorNotRecognized(selector, sender: sender, target: self)
                    }
                }

                /// Whether `perform(_:with:)` handles `selector` (written by @SelectorTarget).
                func responds(to selector: Selector) -> Bool {
                    switch selector.name {
                    case "legacyTap:":
                        return true
                    case "loadWithData:", "load":
                        return true
                    default:
                        return UIKitFoundationShims._objectResponds(self, to: selector)
                    }
                }
            }

            extension Panel: @preconcurrency SelectorPerforming, @preconcurrency SelectorResponding {
            }
            """,
            macroSpecs: rootSpecs
        )
    }

    func testSwiftNamesGiveSelectors() {
        XCTAssertEqual(SelectorTargetMacro.selectorName(ofSwiftName: "load(data:)"), "loadWithData:")
        XCTAssertEqual(SelectorTargetMacro.selectorName(ofSwiftName: "tapped(_:)"), "tapped:")
        XCTAssertEqual(SelectorTargetMacro.selectorName(ofSwiftName: "close()"), "close")
        XCTAssertEqual(SelectorTargetMacro.selectorName(ofSwiftName: "move(to:animated:)"), "moveTo:animated:")
        XCTAssertNil(SelectorTargetMacro.selectorName(ofSwiftName: "close"))
        XCTAssertNil(SelectorTargetMacro.selectorName(ofSwiftName: "a b(_:)"))
        XCTAssertNil(SelectorTargetMacro.selectorName(ofSwiftName: "f(x)"))
    }

    func testCustomNamesOverloadsAndTrailingParameters() {
        assertMacroExpansion(
            """
            @SelectorTarget
            class Screen {
                @SelectorName("handle:completion:") func handle(_ intent: Intent, completion: (() -> Void)? = nil) {}
                @objc(legacyTap:) func tapped(_ sender: Any?) {}
                func select(_ button: Button) {}
                func select(_ control: Control?) {}
                func select(_ anything: Any) {}
                func changed(_ sender: Control, forEvent event: Event?) {}
                func dragged(_ sender: Control, event: Event) {}
                func load() async {}
                func save() throws {}
                func generic<T>(_ value: T) {}
                static func make() {}
                func swap(_ value: inout Int) {}
                private func `default`() {}
            }
            """,
            expandedSource: """
            class Screen {
                func handle(_ intent: Intent, completion: (() -> Void)? = nil) {}
                @objc(legacyTap:) func tapped(_ sender: Any?) {}
                func select(_ button: Button) {}
                func select(_ control: Control?) {}
                func select(_ anything: Any) {}
                func changed(_ sender: Control, forEvent event: Event?) {}
                func dragged(_ sender: Control, event: Event) {}
                func load() async {}
                func save() throws {}
                func generic<T>(_ value: T) {}
                static func make() {}
                func swap(_ value: inout Int) {}
                private func `default`() {}

                /// Runs the method or setter `selector` names, with `sender` as its argument (written by @SelectorTarget).
                func perform(_ selector: Selector, with sender: Any?) {
                    switch selector.name {
                    case "handle:completion:":
                        if let argument = ObjectiveC._selectorArgument(sender) as (Intent)? {
                            self.handle(argument)
                        } else {
                            ObjectiveC._selectorArgumentMismatch(selector, sender: sender, target: self)
                        }
                    case "legacyTap:":
                        self.tapped(sender)
                    case "select:", "select":
                        if let argument = ObjectiveC._selectorArgument(sender) as (Button)? {
                            self.select(argument)
                        } else if let argument = ObjectiveC._selectorArgument(sender) as (Control)?? {
                            self.select(argument)
                        } else {
                            self.select(ObjectiveC._selectorAnyArgument(sender))
                        }
                    case "changed:forEvent:", "changed":
                        if let argument = ObjectiveC._selectorArgument(sender) as (Control)? {
                            self.changed(argument, forEvent: nil)
                        } else {
                            ObjectiveC._selectorArgumentMismatch(selector, sender: sender, target: self)
                        }
                    case "default":
                        self.`default`()
                    default:
                        ObjectiveC._selectorNotRecognized(selector, sender: sender, target: self)
                    }
                }

                /// Whether `perform(_:with:)` handles `selector` (written by @SelectorTarget).
                func responds(to selector: Selector) -> Bool {
                    switch selector.name {
                    case "handle:completion:":
                        return true
                    case "legacyTap:":
                        return true
                    case "select:", "select":
                        return true
                    case "changed:forEvent:", "changed":
                        return true
                    case "default":
                        return true
                    default:
                        return UIKitFoundationShims._objectResponds(self, to: selector)
                    }
                }
            }

            extension Screen: SelectorPerforming, SelectorResponding {
            }
            """,
            macroSpecs: rootSpecs
        )
    }

    func testPropertiesAndConditions() {
        assertMacroExpansion(
            """
            @SelectorTarget
            class Screen {
                var title: String = ""
                var subtitle: String? { didSet {} }
                let identifier: Int = 0
                var count: Int { 0 }
                static var shared: Int = 0
                #if os(Android)
                func android() {}
                #elseif os(Linux)
                func linux() {}
                #else
                func other() {}
                #endif
            }
            """,
            expandedSource: """
            class Screen {
                var title: String = ""
                var subtitle: String? { didSet {} }
                let identifier: Int = 0
                var count: Int { 0 }
                static var shared: Int = 0
                #if os(Android)
                func android() {}
                #elseif os(Linux)
                func linux() {}
                #else
                func other() {}
                #endif

                /// Runs the method or setter `selector` names, with `sender` as its argument (written by @SelectorTarget).
                func perform(_ selector: Selector, with sender: Any?) {
                    switch selector.name {
                    case "title":
                        _ = self.title
                    case "setTitle:":
                        if let argument = ObjectiveC._selectorArgument(sender) as (String)? {
                            self.title = argument
                        } else {
                            ObjectiveC._selectorArgumentMismatch(selector, sender: sender, target: self)
                        }
                    case "subtitle":
                        _ = self.subtitle
                    case "setSubtitle:":
                        if let argument = ObjectiveC._selectorArgument(sender) as (String)?? {
                            self.subtitle = argument
                        } else {
                            ObjectiveC._selectorArgumentMismatch(selector, sender: sender, target: self)
                        }
                    case "identifier":
                        _ = self.identifier
                    case "count":
                        _ = self.count
                    #if (os(Android))
                    case "android":
                        self.android()
                    #endif
                    #if (!((os(Android))) && (os(Linux)))
                    case "linux":
                        self.linux()
                    #endif
                    #if (!((os(Android)) || (os(Linux))))
                    case "other":
                        self.other()
                    #endif
                    default:
                        ObjectiveC._selectorNotRecognized(selector, sender: sender, target: self)
                    }
                }

                /// Whether `perform(_:with:)` handles `selector` (written by @SelectorTarget).
                func responds(to selector: Selector) -> Bool {
                    switch selector.name {
                    case "title":
                        return true
                    case "setTitle:":
                        return true
                    case "subtitle":
                        return true
                    case "setSubtitle:":
                        return true
                    case "identifier":
                        return true
                    case "count":
                        return true
                    #if (os(Android))
                    case "android":
                        return true
                    #endif
                    #if (!((os(Android))) && (os(Linux)))
                    case "linux":
                        return true
                    #endif
                    #if (!((os(Android)) || (os(Linux))))
                    case "other":
                        return true
                    #endif
                    default:
                        return UIKitFoundationShims._objectResponds(self, to: selector)
                    }
                }
            }

            extension Screen: SelectorPerforming, SelectorResponding {
            }
            """,
            macroSpecs: rootSpecs
        )
    }

    func testDiagnostics() {
        assertMacroExpansion(
            """
            @SelectorTarget
            struct Model {}
            """,
            expandedSource: """
            struct Model {}
            """,
            diagnostics: [DiagnosticSpec(message: "@SelectorTarget can only be attached to a class", line: 1, column: 1)],
            macroSpecs: rootSpecs
        )
        assertMacroExpansion(
            """
            @SelectorTarget
            class Screen {
                func perform(_ selector: Selector, with sender: Any?) {}
            }
            """,
            expandedSource: """
            class Screen {
                func perform(_ selector: Selector, with sender: Any?) {}
            }

            extension Screen: SelectorPerforming, SelectorResponding {
            }
            """,
            diagnostics: [
                DiagnosticSpec(
                    message: "@SelectorTarget writes perform(_:with:) and responds(to:); remove this declaration or the macro",
                    line: 3, column: 10
                )
            ],
            macroSpecs: rootSpecs
        )
    }
}
