import Foundation
import Testing
@testable import IBCodegenCore

/// The tool's folder, found from this file.
private let toolRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
private let repoRoot = toolRoot.deletingLastPathComponent().deletingLastPathComponent()
private let fixtures = toolRoot.appendingPathComponent("Fixtures")
private let generatedDir = repoRoot.appendingPathComponent("Tests/UIKitTests/InterfaceBuilder/Generated")

private func fixtureDocuments() throws -> [IBDocument] {
    try Workspace.documentFiles([fixtures.path]).map { try IBDocument(contentsOf: URL(fileURLWithPath: $0)) }.sorted { $0.path < $1.path }
}

/// The options `make ib-fixtures` generates the UIKit tests' documents with.
private func fixtureOptions() -> GeneratorOptions {
    var options = GeneratorOptions()
    options.moduleName = "UIKitTests"
    options.namespace = "IBFixtures"
    // As the Makefile's `--swift-sources`: the tests' classes, so the generator knows the outlets' declared classes.
    options.scan(swiftSources: [repoRoot.appendingPathComponent("Tests/UIKitTests/InterfaceBuilderTests.swift").path, fixtures.path])
    return options
}

private func document(_ xml: String, name: String = "Sample.xib") throws -> IBDocument {
    try IBDocument(data: Data(xml.utf8), path: "/tmp/\(name)")
}

private func xib(_ objects: String, resources: String = "") -> String {
    """
    <?xml version="1.0" encoding="UTF-8"?>
    <document type="com.apple.InterfaceBuilder3.CocoaTouch.XIB" version="3.0" toolsVersion="22000" targetRuntime="iOS.CocoaTouch">
        <objects>
            <placeholder placeholderIdentifier="IBFilesOwner" id="-1" userLabel="File's Owner" customClass="Owner"/>
            <placeholder placeholderIdentifier="IBFirstResponder" id="-2" customClass="UIResponder"/>
            \(objects)
        </objects>
        <resources>\(resources)</resources>
    </document>
    """
}

struct GeneratorTests {
    /// The checked-in code the UIKit tests run is what the generator makes from the fixtures now.
    @Test func generatedFixturesAreUpToDate() throws {
        let files = Generator.generate(try fixtureDocuments(), options: fixtureOptions())
        #expect(files.count == 13)
        // Only the outlets PromotedOutlet.xib declares as subclasses, which it's there to show.
        let expected: [String: [String]] = [
            "PromotedOutlet.xib.swift": [
                "PromotedOutlet.xib: outlet caption of IBFixturePromotionOwner: UILabel promoted to IBFixtureCaptionLabel",
                "PromotedOutlet.xib: outlet detail of IBFixturePromotionOwner: IBFixtureBaseLabel promoted to IBFixtureFancyLabel",
            ],
        ]
        for file in files {
            let existing = try String(contentsOf: generatedDir.appendingPathComponent(file.fileName), encoding: .utf8)
            #expect(existing == file.contents, "\(file.fileName) is out of date: run `make ib-fixtures`")
            #expect(file.warnings.sorted() == expected[file.fileName] ?? [], "\(file.warnings)")
        }
    }

    @Test func fixturesAreFullyCovered() throws {
        let docs = try fixtureDocuments()
        _ = Generator.generate(docs, options: fixtureOptions())
        var coverage = Coverage()
        for d in docs { coverage.add(d) }
        #expect(coverage.unhandledElements.isEmpty, "\(coverage.unhandledElements)")
        #expect(coverage.unhandledAttributes.isEmpty, "\(coverage.unhandledAttributes)")
        #expect(coverage.elements > 200)
    }

    @Test func viewsBecomeCoderInitsPropertiesAndConstraints() throws {
        let doc = try document(xib("""
            <view contentMode="scaleToFill" id="v-1" customClass="Card" customModule="Cards">
                <rect key="frame" x="0.0" y="0.0" width="100" height="50"/>
                <subviews>
                    <label opaque="NO" text="Hi &quot;there&quot;" numberOfLines="0" translatesAutoresizingMaskIntoConstraints="NO" id="l-1">
                        <rect key="frame" x="0.0" y="0.0" width="10" height="10"/>
                        <fontDescription key="fontDescription" type="system" weight="semibold" pointSize="13"/>
                    </label>
                </subviews>
                <constraints>
                    <constraint firstItem="l-1" firstAttribute="width" secondItem="v-1" secondAttribute="width" multiplier="1:2" constant="4" priority="999" id="c-1"/>
                </constraints>
            </view>
            """))
        let code = Generator.generate([doc], options: GeneratorOptions())[0].contents
        #expect(code.contains("import Cards"))
        // A custom view is asked for its replacement (`awakeAfter(using:)`) with the coder it was made with.
        #expect(code.contains("let o_v_1_coder = loader.coder()"))
        #expect(code.contains("let o_v_1 = IBRuntime.make(Card.self, o_v_1_coder)"))
        #expect(code.contains("let o_v_1_awake = IBRuntime.awakeAfter(o_v_1, o_v_1_coder)"))
        #expect(code.contains("o_l_1.text = \"Hi \\\"there\\\"\""))
        #expect(code.contains("o_l_1.numberOfLines = 0"))
        #expect(code.contains("o_l_1.font = UIFont.systemFont(ofSize: 13, weight: .semibold)"))
        #expect(code.contains("NSLayoutConstraint(item: o_l_1, attribute: .width, relatedBy: .equal, toItem: o_v_1, attribute: .width, multiplier: 0.5, constant: 4)"))
        #expect(code.contains("c_c_1.priority = UILayoutPriority(rawValue: 999)"))
        #expect(code.contains("UINib.register(name: \"Sample\", bundle: nil) { instantiate($0) }"))
        #expect(code.contains("return [o_v_1_awake]"))
    }

    @Test func aReplacedViewsSuperviewGetsTheReplacement() throws {
        let doc = try document(xib("""
            <view contentMode="scaleToFill" id="r-1">
                <rect key="frame" x="0.0" y="0.0" width="100" height="50"/>
                <subviews>
                    <view contentMode="scaleToFill" translatesAutoresizingMaskIntoConstraints="NO" id="p-1" customClass="Placeholder">
                        <rect key="frame" x="0.0" y="0.0" width="10" height="10"/>
                        <constraints>
                            <constraint firstAttribute="height" constant="10" id="c-2"/>
                        </constraints>
                    </view>
                </subviews>
                <constraints>
                    <constraint firstItem="p-1" firstAttribute="top" secondItem="r-1" secondAttribute="top" id="c-1"/>
                </constraints>
            </view>
            """))
        let code = Generator.generate([doc], options: GeneratorOptions())[0].contents
        #expect(code.contains("o_r_1.addSubview(o_p_1_awake)"))
        #expect(code.contains("NSLayoutConstraint(item: o_p_1_awake, attribute: .top, relatedBy: .equal, toItem: o_r_1, attribute: .top"))
        // Its own constraints were decoded with it, so they name it.
        #expect(code.contains("NSLayoutConstraint(item: o_p_1, attribute: .height"))
        #expect(code.contains("o_p_1.addConstraint(c_c_2)"))
        #expect(code.contains("loader.awakeFromNib([o_r_1, o_p_1_awake])"))
    }

    @Test func documentsWithTheSameNameAreReported() throws {
        let a = try IBDocument(data: Data(xib("<view contentMode=\"scaleToFill\" id=\"v-1\"/>").utf8), path: "a/Same.xib")
        let b = try IBDocument(data: Data(xib("<view contentMode=\"scaleToFill\" id=\"v-1\"/>").utf8), path: "b/Same.xib")
        let files = Generator.generate([a, b], options: GeneratorOptions())
        #expect(files.map(\.fileName) == ["Same.xib.swift", "Same.xib_2.swift", "InterfaceBuilderFiles.swift"])
        #expect(files[0].warnings.isEmpty)
        #expect(files[1].warnings.count == 1)
        #expect(files[1].warnings.first?.contains("a/Same.xib has the same name") == true)
    }

    @Test func localizedDocumentsLookUpTheirStrings() throws {
        let doc = try IBDocument(data: Data(xib("""
            <label text="Hello" id="l-9"><rect key="frame" x="0" y="0" width="1" height="1"/></label>
            """).utf8), path: "/app/Base.lproj/Greeting.xib")
        let code = Generator.generate([doc], options: GeneratorOptions())[0].contents
        #expect(code.contains("loader.localized(\"l-9.text\", \"Hello\", table: \"Greeting\")"))
    }

    @Test func actionsCallTheScannedSwiftMethod() throws {
        var options = GeneratorOptions()
        options.actions.scan("""
            @IBAction private func save(sender: Any) {}
            @IBAction @objc(customSelector:) func renamed(_ x: Any) {}
            """)
        let doc = try document(xib("""
            <button buttonType="system" id="b-1">
                <connections>
                    <action selector="saveWithSender:" destination="-1" eventType="touchUpInside" id="a-1"/>
                    <action selector="customSelector:" destination="-1" eventType="touchDown" id="a-2"/>
                    <action selector="guessed:forEvent:" destination="-1" eventType="valueChanged" id="a-3"/>
                    <action selector="copy:" destination="-2" eventType="touchUpInside" id="a-4"/>
                </connections>
            </button>
            """))
        let code = Generator.generate([doc], options: options)[0].contents
        #expect(code.contains("target?.save(sender: IBRuntime.cast(sender))"))
        #expect(code.contains("action: \"customSelector:\", for: .touchDown, to: owner, call: { [weak target = owner] sender, event in target?.renamed(IBRuntime.cast(sender)) })"))
        #expect(code.contains("target?.guessed(IBRuntime.cast(sender), forEvent: IBRuntime.event(event))"))
        #expect(code.contains("action: \"copy:\", for: .touchUpInside, to: nil, call: nil)"))
    }

    @Test func unsupportedContentIsReported() throws {
        let doc = try document(xib("""
            <tableView style="grouped" dataMode="static" id="t-1">
                <sections><tableViewSection id="s-1"/></sections>
            </tableView>
            <glkView id="g-1"/>
            """))
        let file = Generator.generate([doc], options: GeneratorOptions())[0]
        #expect(file.warnings.contains { $0.contains("static table view cells") })
        #expect(file.warnings.contains { $0.contains("<glkView>") })
        var coverage = Coverage()
        coverage.add(doc)
        #expect(coverage.unhandledElements["glkView"] == 1)
    }

    @Test func namedColorsFallBackToTheirSavedValue() throws {
        let doc = try document(xib("""
            <view id="v-2"><color key="backgroundColor" name="brand"/></view>
            """, resources: """
            <namedColor name="brand"><color red="1" green="0.5" blue="0.0" alpha="1" colorSpace="custom" customColorSpace="sRGB"/></namedColor>
            """))
        let code = Generator.generate([doc], options: GeneratorOptions())[0].contents
        #expect(code.contains("o_v_2.backgroundColor = loader.color(named: \"brand\", fallback: UIColor(red: 1, green: 0.5, blue: 0.0, alpha: 1))"))
    }
}

struct ActionSignatureTests {
    @Test func selectorsFollowSwiftsObjCNaming() {
        #expect(ActionSignatures.selector(base: "tap", labels: []) == "tap")
        #expect(ActionSignatures.selector(base: "tap", labels: [nil]) == "tap:")
        #expect(ActionSignatures.selector(base: "tap", labels: ["sender"]) == "tapWithSender:")
        #expect(ActionSignatures.selector(base: "tap", labels: ["withSender"]) == "tapWithSender:")
        #expect(ActionSignatures.selector(base: "tap", labels: [nil, "forEvent"]) == "tap:forEvent:")
        #expect(ActionSignatures.labels("_ sender: Any, forEvent event: UIEvent") == [nil, "forEvent"])
        #expect(ActionSignatures.labels("") == [])
    }

    @Test func unknownSelectorsAreGuessed() {
        let s = ActionSignatures()
        #expect(s.method(for: "done") == .init(baseName: "done", labels: []))
        #expect(s.method(for: "done:") == .init(baseName: "done", labels: [nil]))
        #expect(s.method(for: "doneWithSender:") == .init(baseName: "done", labels: ["sender"]))
        #expect(s.method(for: "showWithdrawals:") == .init(baseName: "showWithdrawals", labels: [nil]))
        #expect(s.method(for: "changed:forEvent:") == .init(baseName: "changed", labels: [nil, "forEvent"]))
    }
}

struct OutletStripperTests {
    @Test func outletsBecomeStoredPropertiesAndPrivateOnesInternal() {
        let source = """
        final class Cell: UITableViewCell {
            @IBOutlet weak var title: UILabel!
            @IBOutlet private weak var icon: UIImageView?
            private @IBOutlet var badges: [UILabel]!
            @IBOutlet
            fileprivate(set) var footer: UIView!
            // @IBOutlet weak var commented: UILabel!
            let text = "@IBOutlet private var inString"
            private var untouched = 0
            @IBAction private func tap(_ sender: Any) {}
            @IBAction func done() {}
            @IBAction func changed(_ sender: UISwitch, forEvent event: UIEvent) {}
            @IBAction func run(_ completion: (Int) -> Void) {}
            @IBSegueAction fileprivate func make(_ coder: NSCoder) -> UIViewController? { nil }
        }
        """
        let result = OutletStripper.rewrite(source)
        #expect(result.outlets == 4)
        #expect(result.actions == 2)
        #expect(result.text.contains("    weak var title: UILabel!"))
        #expect(result.text.contains("    weak var icon: UIImageView?"))
        #expect(result.text.contains("    var badges: [UILabel]!"))
        #expect(result.text.contains("    var footer: UIView!"))
        #expect(result.text.contains("// @IBOutlet weak var commented: UILabel!"))
        #expect(result.text.contains("\"@IBOutlet private var inString\""))
        #expect(result.text.contains("private var untouched = 0"))
        #expect(result.text.contains("@IBAction func tap(_ sender: Any) {}"))
        #expect(result.text.contains("    func done() {}"))
        #expect(result.text.contains("    func changed(_ sender: UISwitch, forEvent event: UIEvent) {}"))
        #expect(result.text.contains("@IBAction func run(_ completion: (Int) -> Void) {}"))
        #expect(result.text.contains("@IBSegueAction func make("))
        #expect(!OutletStripper.rewrite(result.text).changed)
    }

    /// `internal` in a private extension conflicts with its access, a warning that builds with warnings as errors
    /// reject: the actions move to an extension without the modifier instead.
    @Test func actionsInPrivateExtensionsMoveToAPlainExtension() {
        let source = """
        private extension Card {
            @IBAction func tapped(_ sender: UIButton) {}
            func helper() { let s = "{"; _ = s }
            @IBAction private func held(_ sender: UIButton) {}
        }
        fileprivate extension Card where Self: AnyObject {
            @IBAction func other(_ sender: Any) {}
        }
        extension Card {
            @IBAction func plain(_ sender: Any) {}
        }
        @MainActor private extension Card {
            func first() {}

            // Pressed.
            @IBAction func pressed(_ sender: Any, forEvent event: UIEvent) {
                if true { first() }
            }

            func last() {}
        }
        """
        let result = OutletStripper.rewrite(source)
        #expect(result.text == """
        private extension Card {
            func helper() { let s = "{"; _ = s }
        }

        extension Card {
            @IBAction func tapped(_ sender: UIButton) {}

            @IBAction func held(_ sender: UIButton) {}
        }
        extension Card where Self: AnyObject {
            @IBAction func other(_ sender: Any) {}
        }
        extension Card {
            @IBAction func plain(_ sender: Any) {}
        }
        @MainActor private extension Card {
            func first() {}

            func last() {}
        }

        @MainActor extension Card {
            // Pressed.
            func pressed(_ sender: Any, forEvent event: UIEvent) {
                if true { first() }
            }
        }
        """)
        #expect(!result.text.contains("internal"))
        #expect(result.madeInternal == 4)
        #expect(!OutletStripper.rewrite(result.text).changed)
    }

    @Test func actionsThatCantMoveBecomeInternal() {
        // One inside an `#if` of the extension, or on a line with other code, can't move as a whole.
        let source = """
        private extension Card {
            #if DEBUG
            @IBAction func debug(_ sender: Any) {}
            #endif
            @IBAction func a(_ sender: Any) {}; func b() {}
        }
        """
        let result = OutletStripper.rewrite(source)
        #expect(result.text == """
        private extension Card {
            #if DEBUG
            @IBAction internal func debug(_ sender: Any) {}
            #endif
            @IBAction internal func a(_ sender: Any) {}; func b() {}
        }
        """)
        #expect(result.madeInternal == 2)
        #expect(!OutletStripper.rewrite(result.text).changed)
    }

    @Test func attributesCanBeKeptForIOS() {
        let source = """
        final class Cell: UITableViewCell {
            @IBOutlet private weak var title: UILabel!
            @MainActor @IBOutletCollection(UILabel) var labels: [UILabel]!
            @IBAction func done() {}
            @IBAction func tap(_ sender: Any) {}
            let a = 1; @IBOutlet var inline: UIView!
        }
        """
        let result = OutletStripper.rewrite(source, keepingAttributesIf: "_runtime(_ObjC)")
        #expect(result.text == """
        final class Cell: UITableViewCell {
            #if _runtime(_ObjC)
            @IBOutlet
            #endif
            weak var title: UILabel!
            #if _runtime(_ObjC)
            @IBOutletCollection(UILabel)
            #endif
            @MainActor var labels: [UILabel]!
            #if _runtime(_ObjC)
            @IBAction
            #endif
            func done() {}
            @IBAction func tap(_ sender: Any) {}
            let a = 1; var inline: UIView!
        }
        """)
        #expect(result.outlets == 3)
        #expect(!OutletStripper.rewrite(result.text, keepingAttributesIf: "_runtime(_ObjC)").changed)
    }

    @Test func defaultStringsDontChangeTheArgumentCount() {
        let result = OutletStripper.rewrite(#"@IBAction func tap(_ sender: Any? = "a,b)") {}"#)
        #expect(!result.changed)
        #expect(result.text == #"@IBAction func tap(_ sender: Any? = "a,b)") {}"#)
    }
}

/// A framework's classes, as a framework's source declares them, for the index.
private let frameworkSource = """
    open class NSLayoutConstraint {}
    open class CALayer { open var cornerRadius: CGFloat = 0; open var masksToBounds = false }
    open class UIResponder: NSObject {}
    open class UIView: UIResponder {
        open var layer: CALayer { _layer }
        open var clipsToBounds = false
        var internalDetail = 0
    }
    open class UILabel: UIView { open var text: String? }
    open class UIViewController: UIResponder { open var view: UIView! }
    extension NSObject { public var accessibilityLabel: String? { get { nil } set {} } }
    """

private func indexedOptions(module: String = "App", imports: [String] = [], sources: [String: String]) -> GeneratorOptions {
    var options = GeneratorOptions()
    options.moduleName = module
    options.imports = imports
    options.index.add(frameworkSource, module: "UIKit", framework: true)
    for (module, source) in sources.sorted(by: { $0.key < $1.key }) { options.index.add(source, module: module) }
    return options
}

struct SwiftIndexTests {
    @Test func readsTypesMembersAndTheirAccess() throws {
        var index = SwiftIndex()
        index.add("""
            import UIKit
            // class NotAClass: UIView {}
            @objc(LegacyBadge) public final class Badge: UIView, Themeable {
                #if _runtime(_ObjC)
                @IBOutlet
                #endif
                weak var label: UILabel?
                @IBInspectable public private(set) var style: String = "plain"
                public var kind: Kind = .plain
                private let secret = "{ not a brace }"
                class func make() -> Badge { Badge() }
                func refresh() { let local = 1; _ = local }
                @IBAction func `continue`(_ sender: Any) {}
                enum Kind { case plain }
                final class Inner: UIView {}
            }
            class Box<Content>: UIView {}
            public extension Badge { @objc var tint: UIColor? { nil } }
            protocol Themeable { var theme: String { get } }
            """, module: "Kit")
        let badge = try #require(index.type(named: "Badge", in: "Kit"))
        #expect(badge.access == .public && badge.isClass && !badge.isGeneric)
        #expect(badge.inherited == "UIView")
        #expect(index.type(named: "LegacyBadge", in: "Kit")?.name == "Badge")
        #expect(index.type(named: "Badge.Inner", in: "Kit")?.inherited == "UIView")
        #expect(index.type(named: "Box", in: "Kit")?.isGeneric == true)
        #expect(index.type(named: "NotAClass", in: "Kit") == nil)
        #expect(badge.members["label"]?.isKeyValueCoded == true)   // @IBOutlet kept for iOS under #if
        #expect(badge.members["label"]?.type == "UILabel")
        #expect(badge.members["style"]?.access == .public)
        #expect(badge.members["style"]?.setterAccess == .private)
        #expect(badge.members["kind"]?.isKeyValueCoded == false)
        #expect(badge.members["secret"]?.setterAccess == .private)
        #expect(badge.members["refresh"]?.isFunction == true)
        #expect(badge.members["continue"]?.isFunction == true)
        #expect(badge.members["make"] == nil)    // a class method
        #expect(badge.members["local"] == nil)   // a function's local
        #expect(index.extensionMembers["Badge"]?["tint"]?.access == .public)
        #expect(index.extensionMembers["Badge"]?["tint"]?.isKeyValueCoded == true)
        #expect(index.type(named: "Themeable", in: "Kit")?.isProtocol == true)
    }

    @Test func membersAreFoundUpTheSuperclassChain() {
        var index = SwiftIndex()
        index.add(frameworkSource, module: "UIKit", framework: true)
        index.add("class Card: UILabel { var title = \"\" }\nclass Loose: SomethingUnread {}", module: "App")
        guard case .found(let m, let owner) = index.member("clipsToBounds", ofClass: "Card", in: "App") else {
            Issue.record("clipsToBounds isn't found")
            return
        }
        #expect(owner.name == "UIView" && m.isKeyValueCoded)
        #expect(index.member("accessibilityLabel", ofClass: "Card", in: "App") != .absent)
        #expect(index.member("cornerRadius", ofClass: "Card", in: "App") == .absent)
        // A framework's internal members aren't its API.
        #expect(index.member("internalDetail", ofClass: "Card", in: "App") == .absent)
        // Where the chain leaves the index, it can't tell.
        #expect(index.member("anything", ofClass: "Loose", in: "App") == .unknown)
        #expect(index.member("anything", ofClass: "Unread", in: "App") == .unknown)
        // A class whose first inherited name is a protocol is a root class: with the framework read, it's known.
        index.add("protocol Tinted {}\nclass Swatch: Tinted { var hue = 0 }", module: "App")
        #expect(index.member("anything", ofClass: "Swatch", in: "App") == .absent)
    }
}

extension SwiftIndexTests {
    @Test func aFilesOwnTypeDoesNotHideTheModulesTypeOfTheSameName() throws {
        // Two files of a module: one keeps a `Row` to itself, the other declares the module's `Row`.
        for files in [["fileprivate class Row: UIView {}", "class Row: UILabel {}"],
                      ["class Row: UILabel {}", "private class Row: UIView {}"]] {
            var index = SwiftIndex()
            for file in files { index.add(file, module: "Kit") }
            let row = try #require(index.type(named: "Row", in: "Kit"))
            #expect(row.inherited == "UILabel", "\(files)")
            #expect(row.access == .internal, "\(files)")
        }
    }
}

struct IndexedGeneratorTests {
    private func generate(_ objects: String, _ options: GeneratorOptions) throws -> GeneratedFile {
        Generator.generate([try document(xib(objects))], options: options)[0]
    }

    @Test func mapViewsKeepTheirSettings() throws {
        let file = Generator.generate([try document(xib("""
            <mapView clipsSubviews="YES" contentMode="scaleToFill" mapType="satellite" showsUserLocation="YES" \
            rotateEnabled="NO" showsCompass="NO" id="m-1">
                <rect key="frame" x="0.0" y="0.0" width="100" height="100"/>
            </mapView>
            """))], options: GeneratorOptions())[0]
        #expect(file.contents.contains("import MapKit"))
        #expect(file.contents.contains("o_m_1.mapType = .satellite"))
        #expect(file.contents.contains("o_m_1.showsUserLocation = true"))
        #expect(file.contents.contains("o_m_1.isRotateEnabled = false"))
        #expect(file.contents.contains("o_m_1.showsCompass = false"))
    }

    @Test func configuredButtonsShowTheirConfigurationsTitle() throws {
        let file = Generator.generate([try document(xib("""
            <button opaque="NO" contentMode="scaleToFill" buttonType="system" id="b-1">
                <rect key="frame" x="0.0" y="0.0" width="100" height="32"/>
                <state key="normal" title="Button"/>
                <buttonConfiguration key="configuration" style="plain" title="Most recent"/>
            </button>
            <button opaque="NO" contentMode="scaleToFill" buttonType="system" id="b-2">
                <rect key="frame" x="0.0" y="0.0" width="100" height="32"/>
                <state key="normal" title="Classic"/>
            </button>
            """))], options: GeneratorOptions())[0]
        #expect(!file.contents.contains("o_b_1.setTitle("))
        #expect(file.contents.contains("Most recent"))
        #expect(file.contents.contains("o_b_2.setTitle(\"Classic\", for: .normal)"))
        #expect(!file.warnings.contains { $0.contains("title") })
    }

    /// Interface Builder writes a controller's legacy layout guides as `type="top"` and `type="bottom"`: a view
    /// pinned below the top guide is pinned to the safe area's top, not to the view's bottom.
    @Test func legacyLayoutGuidesMapOntoTheSafeArea() throws {
        let board = try document("""
            <?xml version="1.0" encoding="UTF-8"?>
            <document type="com.apple.InterfaceBuilder3.CocoaTouch.Storyboard.XIB" version="3.0" toolsVersion="22000" targetRuntime="iOS.CocoaTouch" initialViewController="c-1">
                <scenes>
                    <scene sceneID="s-1">
                        <objects>
                            <viewController id="c-1" sceneMemberID="viewController">
                                <layoutGuides>
                                    <viewControllerLayoutGuide type="top" id="g-t"/>
                                    <viewControllerLayoutGuide type="bottom" id="g-b"/>
                                </layoutGuides>
                                <view key="view" contentMode="scaleToFill" id="v-1">
                                    <rect key="frame" x="0.0" y="0.0" width="320" height="480"/>
                                    <subviews>
                                        <view contentMode="scaleToFill" translatesAutoresizingMaskIntoConstraints="NO" id="v-2">
                                            <rect key="frame" x="0.0" y="20" width="320" height="460"/>
                                        </view>
                                    </subviews>
                                    <constraints>
                                        <constraint firstItem="v-2" firstAttribute="top" secondItem="g-t" secondAttribute="bottom" id="k-1"/>
                                        <constraint firstItem="g-b" firstAttribute="top" secondItem="v-2" secondAttribute="bottom" id="k-2"/>
                                    </constraints>
                                </view>
                            </viewController>
                            <placeholder placeholderIdentifier="IBFirstResponder" id="f-1" sceneMemberID="firstResponder"/>
                        </objects>
                    </scene>
                </scenes>
            </document>
            """, name: "Guides.storyboard")
        let file = Generator.generate([board], options: GeneratorOptions())[0]
        #expect(file.contents.contains("NSLayoutConstraint(item: o_v_2, attribute: .top, relatedBy: .equal, toItem: o_v_1.safeAreaLayoutGuide, attribute: .top"))
        #expect(file.contents.contains("NSLayoutConstraint(item: o_v_1.safeAreaLayoutGuide, attribute: .bottom, relatedBy: .equal, toItem: o_v_2, attribute: .bottom"))
    }

    /// A document that isn't UTF-8 is an error, not a crash in the XML parser.
    @Test func aDocumentThatIsntUTF8IsRefused() {
        let bytes = Data([UInt8(ascii: "<")] + [UInt8](repeating: 0xFF, count: 40) + [UInt8(ascii: "&")])
        #expect(throws: (any Error).self) { try IBDocument(data: bytes, path: "/tmp/Broken.xib") }
    }

    /// A processing instruction other than the XML declaration is an error, not a crash in the XML parser.
    @Test func aProcessingInstructionIsRefused() throws {
        let body = xib("<view contentMode=\"scaleToFill\" id=\"v-1\"/>")
        let withInstruction = body.replacingOccurrences(of: "<document ", with: "<?studio?>\n<document ")
        #expect(throws: (any Error).self) { try document(withInstruction) }
        #expect(throws: Never.self) { try document(body) }
    }

    /// A hand-edited storyboard can have a controller without an id: it's still generated, under a name of its own.
    @Test func aControllerWithoutAnIdStillGenerates() throws {
        let board = try document("""
            <?xml version="1.0" encoding="UTF-8"?>
            <document type="com.apple.InterfaceBuilder3.CocoaTouch.Storyboard.XIB" version="3.0" toolsVersion="22000" targetRuntime="iOS.CocoaTouch">
                <scenes>
                    <scene sceneID="s-1">
                        <objects>
                            <viewController storyboardIdentifier="studios" sceneMemberID="viewController">
                                <view key="view" contentMode="scaleToFill" id="v-1">
                                    <rect key="frame" x="0.0" y="0.0" width="320" height="480"/>
                                </view>
                            </viewController>
                        </objects>
                    </scene>
                </scenes>
            </document>
            """, name: "NoID.storyboard")
        let file = Generator.generate([board], options: GeneratorOptions())[0]
        #expect(file.contents.contains("\"studios\""))
    }

    @Test func pageViewControllerScenesCarryTheirTransitionStyle() throws {
        let board = try document("""
            <?xml version="1.0" encoding="UTF-8"?>
            <document type="com.apple.InterfaceBuilder3.CocoaTouch.Storyboard.XIB" version="3.0" toolsVersion="22000" targetRuntime="iOS.CocoaTouch" initialViewController="p-1">
                <scenes>
                    <scene sceneID="s-1">
                        <objects>
                            <pageViewController transitionStyle="scroll" navigationOrientation="vertical" spineLocation="none" id="p-1" sceneMemberID="viewController"/>
                            <placeholder placeholderIdentifier="IBFirstResponder" id="f-1" sceneMemberID="firstResponder"/>
                        </objects>
                    </scene>
                </scenes>
            </document>
            """, name: "Pages.storyboard")
        let file = Generator.generate([board], options: GeneratorOptions())[0]
        #expect(file.contents.contains("""
            coderValues: ["transitionStyle": UIPageViewController.TransitionStyle.scroll, \
            "navigationOrientation": UIPageViewController.NavigationOrientation.vertical, \
            "spineLocation": UIPageViewController.SpineLocation.none], make:
            """))
        #expect(!file.warnings.contains { $0.contains("transitionStyle") })
    }

    @Test func classesMissingFromTheirModuleAreBuiltAsTheirElementsClass() throws {
        let file = try generate("""
            <view contentMode="scaleToFill" id="v-1" customClass="Gone" customModule="App" customModuleProvider="target"/>
            <view contentMode="scaleToFill" id="v-2" customClass="FromSDK" customModule="SDK"/>
            """, indexedOptions(sources: ["App": "class Present: UIView {}"]))
        #expect(file.contents.contains("let o_v_1 = IBRuntime.make(UIView.self, o_v_1_coder)"))
        #expect(file.warnings.contains { $0.contains("there's no class Gone in App") })
        // A module the index didn't read is taken at its word.
        #expect(file.contents.contains("IBRuntime.make(FromSDK.self"))
        #expect(file.contents.contains("import SDK"))
    }

    @Test func objcNamesBecomeSwiftNames() throws {
        let file = try generate("""
            <view contentMode="scaleToFill" id="v-1" customClass="LegacyCard" customModule="App" customModuleProvider="target"/>
            """, indexedOptions(sources: ["App": "@objc(LegacyCard) class Card: UIView {}"]))
        #expect(file.contents.contains("IBRuntime.make(Card.self"))
        #expect(file.warnings.isEmpty)
    }

    @Test func classesInModulesThatCantBeImportedAreMadeByName() throws {
        // The document's module is below the class's: iOS finds the class by name at run time.
        let file = try generate("""
            <view contentMode="scaleToFill" id="v-1" customClass="Separator" customModule="Upper"/>
            """, indexedOptions(module: "Lower", sources: ["Lower": "", "Upper": "public class Separator: UIView {}"]))
        #expect(file.contents.contains("let o_v_1 = IBRuntime.make(className: \"Upper.Separator\", UIView.self, o_v_1_coder)"))
        #expect(!file.contents.contains("import Upper"))
    }

    @Test func runtimeAttributesThatKeyValueCodingCantSetAreLeftOut() throws {
        let file = try generate("""
            <label opaque="NO" text="Hi" id="l-1" customClass="Title" customModule="App" customModuleProvider="target">
                <rect key="frame" x="0" y="0" width="1" height="1"/>
                <userDefinedRuntimeAttributes>
                    <userDefinedRuntimeAttribute type="string" keyPath="token" value="large"/>
                    <userDefinedRuntimeAttribute type="string" keyPath="tokenName" value="large"/>
                    <userDefinedRuntimeAttribute type="number" keyPath="cornerRadius"><real key="value" value="4"/></userDefinedRuntimeAttribute>
                    <userDefinedRuntimeAttribute type="number" keyPath="layer.cornerRadius"><real key="value" value="4"/></userDefinedRuntimeAttribute>
                    <userDefinedRuntimeAttribute type="boolean" keyPath="layer.maskToBounds" value="YES"/>
                    <userDefinedRuntimeAttribute type="string" keyPath="accessibilityLabel" value="Title"/>
                </userDefinedRuntimeAttributes>
            </label>
            """, indexedOptions(sources: ["App": """
                class Title: UILabel {
                    var token: Token = .small
                    @IBInspectable var tokenName: String? { get { nil } set {} }
                }
                enum Token { case small }
                """]))
        let code = file.contents
        #expect(!code.contains(".token = "))             // not @objc: iOS logs that it can't set it
        #expect(code.contains(".tokenName = \"large\""))
        #expect(!code.contains("o_l_1.cornerRadius"))      // no such property: iOS sets the layer's
        #expect(code.contains("o_l_1.layer.cornerRadius = 4"))
        #expect(!code.contains("maskToBounds"))
        #expect(code.contains("o_l_1.accessibilityLabel = \"Title\""))
        #expect(file.warnings.contains { $0.contains("'token' is left out") && $0.contains("isn't @objc") })
        #expect(file.warnings.contains { $0.contains("'layer.maskToBounds' is left out") && $0.contains("CALayer has no property") })
    }

    @Test func cornerRadiusOfAViewSetsItsLayers() throws {
        // iOS views answer key-value coding for "cornerRadius" with the layer's, though no UIView property has
        // that name; a class with a property of its own of that name keeps it.
        let file = try generate("""
            <view contentMode="scaleToFill" id="v-1">
                <rect key="frame" x="0" y="0" width="48" height="48"/>
                <userDefinedRuntimeAttributes>
                    <userDefinedRuntimeAttribute type="number" keyPath="cornerRadius"><integer key="value" value="24"/></userDefinedRuntimeAttribute>
                </userDefinedRuntimeAttributes>
            </view>
            <view contentMode="scaleToFill" id="v-2" customClass="Badge" customModule="App" customModuleProvider="target">
                <rect key="frame" x="0" y="0" width="12" height="12"/>
                <userDefinedRuntimeAttributes>
                    <userDefinedRuntimeAttribute type="number" keyPath="cornerRadius"><real key="value" value="6"/></userDefinedRuntimeAttribute>
                </userDefinedRuntimeAttributes>
            </view>
            <view contentMode="scaleToFill" id="v-3" customClass="Plain" customModule="App" customModuleProvider="target">
                <rect key="frame" x="0" y="0" width="12" height="12"/>
                <userDefinedRuntimeAttributes>
                    <userDefinedRuntimeAttribute type="number" keyPath="cornerRadius"><real key="value" value="3"/></userDefinedRuntimeAttribute>
                </userDefinedRuntimeAttributes>
            </view>
            """, indexedOptions(sources: ["App": """
                class Badge: UIView { @IBInspectable var cornerRadius: CGFloat = 0 }
                class Plain: UIView {}
                """]))
        let code = file.contents
        #expect(code.contains("o_v_1.layer.cornerRadius = 24"))
        #expect(code.contains("o_v_2.cornerRadius = 6"))
        #expect(code.contains("o_v_3.layer.cornerRadius = 3"))
        #expect(!file.warnings.contains { $0.contains("cornerRadius") })
    }

    /// A document in App connects outlets and an action of Kit's classes, which App can't all name.
    private static let crossModuleDocument = """
        <view contentMode="scaleToFill" id="v-1" customClass="Slot" customModule="Kit">
            <rect key="frame" x="0" y="0" width="1" height="1"/>
            <subviews>
                <label opaque="NO" text="9:00" id="l-1"><rect key="frame" x="0" y="0" width="1" height="1"/></label>
                <button opaque="NO" contentHorizontalAlignment="center" contentVerticalAlignment="center" buttonType="system" id="b-1">
                    <rect key="frame" x="0" y="0" width="1" height="1"/>
                    <connections>
                        <action selector="tapped:" destination="v-1" eventType="touchUpInside" id="a-1"/>
                    </connections>
                </button>
            </subviews>
            <connections>
                <outlet property="timeLabel" destination="l-1" id="o-1"/>
                <outlet property="titleLabel" destination="l-1" id="o-2"/>
                <outlet property="staleLabel" destination="l-1" id="o-3"/>
            </connections>
        </view>
        <view contentMode="scaleToFill" id="v-2" customClass="Hidden" customModule="Kit">
            <rect key="frame" x="0" y="0" width="1" height="1"/>
            <connections>
                <outlet property="titleLabel" destination="l-1" id="o-4"/>
                <outlet property="staleLabel" destination="l-1" id="o-5"/>
            </connections>
        </view>
        """

    private static let kitSource = """
        public final class Slot: UIView {
            weak var timeLabel: UILabel?
            public weak var titleLabel: UILabel?
            @IBAction func tapped(_ sender: UIButton) {}
        }
        class Hidden: UIView { weak var titleLabel: UILabel? }
        """

    @Test func membersOfOtherModulesThatArentPublicGoThroughKeyValueCoding() throws {
        let file = try generate(Self.crossModuleDocument, indexedOptions(imports: ["Kit"], sources: ["App": "", "Kit": Self.kitSource]))
        let code = file.contents
        // Public: named. Internal: by name, through what Kit registers.
        #expect(code.contains("o_v_1_awake.titleLabel = IBRuntime.cast(o_l_1, connection: \"Sample.xib: outlet titleLabel of Slot\")"))
        #expect(code.contains("IBRuntime.setValue(o_l_1, forKey: \"timeLabel\", of: o_v_1_awake)"))
        #expect(code.contains("IBRuntime.perform(\"tapped:\", on: target, sender: sender, event: event)"))
        // An internal class is made by name, as what App can name, and its outlets are set by name.
        #expect(code.contains("let o_v_2 = IBRuntime.make(className: \"Kit.Hidden\", UIView.self, o_v_2_coder)"))
        #expect(code.contains("IBRuntime.setValue(o_l_1, forKey: \"titleLabel\", of: o_v_2_awake)"))
        // An outlet the class doesn't have can't compile: it's reported and left out.
        #expect(!code.contains("staleLabel"))
        #expect(file.warnings.contains { $0.contains("the outlet 'staleLabel' is left out") })
        // Kit.Hidden, made by name, has no staleLabel either: it isn't set by name, which would fail at run time.
        #expect(file.warnings.contains { $0.contains("the outlet 'staleLabel' is left out: Hidden has no property") })
    }

    @Test func modulesRegisterWhatOtherModulesDocumentsConnect() throws {
        var options = indexedOptions(module: "Kit", sources: ["App": "", "Kit": Self.kitSource])
        options.namespace = "KitFiles"
        options.actions.scan(Self.kitSource)
        options.keyValueDocuments = [try document(xib(Self.crossModuleDocument), name: "Elsewhere.xib")]
        let files = Generator.generate([], options: options)
        try #require(files.map(\.fileName) == ["KitFilesKeyValues.swift", "KitFiles.swift"])
        let code = files[0].contents
        #expect(code.contains("case (let o as Slot, \"timeLabel\"): o.timeLabel = IBRuntime.keyValue(value)"))
        #expect(code.contains("case (let o as Slot, \"titleLabel\"): o.titleLabel = IBRuntime.keyValue(value)"))
        #expect(code.contains("case (let o as Hidden, \"titleLabel\"): o.titleLabel = IBRuntime.keyValue(value)"))
        #expect(code.contains("case (let o as Slot, \"tapped:\"): o.tapped(IBRuntime.cast(sender))"))
        #expect(!code.contains("staleLabel"))
        #expect(files[1].contents.contains("IBRuntime.registerKeyValueCoding(module: \"Kit\", setValue: KitFilesKeyValues.setValue, perform: KitFilesKeyValues.perform)"))
    }

    @Test func genericClassesAreBuiltAsTheirElementsClass() throws {
        let file = try generate("""
            <view contentMode="scaleToFill" id="v-1" customClass="Box" customModule="App" customModuleProvider="target"/>
            """, indexedOptions(sources: ["App": "class Box<Content>: UIView {}"]))
        #expect(file.contents.contains("IBRuntime.make(UIView.self"))
        #expect(file.warnings.contains { $0.contains("Box is generic") })
    }
}

extension IndexedGeneratorTests {
    @Test func classesMadeByNameAreTypedAsTheirClosestVisibleSuperclass() throws {
        // The class is in a module this one can't import, but its superclass is this module's own.
        let file = try generate("""
            <view contentMode="scaleToFill" id="v-1" customClass="Separator" customModule="Upper"/>
            """, indexedOptions(module: "Lower", sources: ["Lower": "open class Rule: UIView {}", "Upper": "public class Separator: Rule {}"]))
        #expect(file.contents.contains("let o_v_1 = IBRuntime.make(className: \"Upper.Separator\", Rule.self, o_v_1_coder)"))
    }

    @Test func keyPathsThroughAnotherModulesMembersThatArentPublicAreLeftOut() throws {
        let file = try generate("""
            <view contentMode="scaleToFill" id="v-1" customClass="Pill" customModule="Kit">
                <rect key="frame" x="0" y="0" width="1" height="1"/>
                <userDefinedRuntimeAttributes>
                    <userDefinedRuntimeAttribute type="string" keyPath="caption.text" value="New"/>
                    <userDefinedRuntimeAttribute type="string" keyPath="badge.tone" value="warm"/>
                    <userDefinedRuntimeAttribute type="string" keyPath="badge.shade" value="dark"/>
                </userDefinedRuntimeAttributes>
            </view>
            """, indexedOptions(imports: ["Kit"], sources: ["App": "", "Kit": """
                public final class Pill: UIView {
                    @objc var caption: UILabel?
                    @objc public var badge: Badge?
                }
                public final class Badge: UIView {
                    @objc var tone: String = ""
                    @objc public var shade: String = ""
                }
                """]))
        let code = file.contents
        // Key-value coding by name only sets one key, so a path through an internal member can't be followed.
        #expect(!code.contains("caption.text"))
        #expect(file.warnings.contains { $0.contains("'caption.text' is left out") && $0.contains("another module's") })
        // A public path that ends in an internal member can't be named either.
        #expect(!code.contains("badge.tone"))
        #expect(!code.contains("forKey: \"tone\""))
        #expect(file.warnings.contains { $0.contains("'badge.tone' is left out") && $0.contains("'tone' of Badge isn't public") })
        // A path that's public all the way is set.
        #expect(code.contains("o_v_1_awake.badge.shade = \"dark\"") || code.contains("o_v_1.badge.shade = \"dark\""))
    }

    @Test func membersOfAnotherModulesGenericOrFilePrivateClassesAreLeftOut() throws {
        let file = try generate("""
            <view contentMode="scaleToFill" id="v-1" customClass="Strip" customModule="Kit">
                <rect key="frame" x="0" y="0" width="1" height="1"/>
                <subviews>
                    <label opaque="NO" text="1" id="l-1"><rect key="frame" x="0" y="0" width="1" height="1"/></label>
                </subviews>
                <connections>
                    <outlet property="item" destination="l-1" id="o-1"/>
                    <outlet property="note" destination="l-1" id="o-2"/>
                </connections>
            </view>
            """, indexedOptions(imports: ["Kit"], sources: ["App": "", "Kit": """
                open class Track<Element>: UIView { @IBOutlet weak var item: UILabel? }
                public final class Strip: Track<Int> { @IBOutlet fileprivate weak var note: UILabel? }
                """]))
        let code = file.contents
        // Neither can be set by name: Kit can't register a generic class's members, nor a file's own.
        #expect(!code.contains("\"item\""))
        #expect(!code.contains("\"note\""))
        #expect(file.warnings.contains { $0.contains("'item' is left out") && $0.contains("Track is generic") })
        #expect(file.warnings.contains { $0.contains("'note' is left out") && $0.contains("make it internal") })
    }

    @Test func keyValueCodingLeavesOutWhatCantBeReachedByName() throws {
        let source = """
            class Holder<Content>: UIView { @IBOutlet weak var label: UILabel? }
            final class Tile: UIView {
                @IBOutlet weak var shown: UILabel?
                @IBOutlet private weak var secret: UILabel?
                @objc var mood: String = ""
                var tone: String = ""
            }
            """
        var options = indexedOptions(module: "Kit", sources: ["App": "", "Kit": source])
        options.namespace = "KitFiles"
        options.keyValueDocuments = [try document(xib("""
            <view contentMode="scaleToFill" id="v-1" customClass="Tile" customModule="Kit">
                <rect key="frame" x="0" y="0" width="1" height="1"/>
                <subviews>
                    <label opaque="NO" text="1" id="l-1"><rect key="frame" x="0" y="0" width="1" height="1"/></label>
                </subviews>
                <userDefinedRuntimeAttributes>
                    <userDefinedRuntimeAttribute type="string" keyPath="mood" value="calm"/>
                    <userDefinedRuntimeAttribute type="string" keyPath="tone" value="warm"/>
                </userDefinedRuntimeAttributes>
                <connections>
                    <outlet property="shown" destination="l-1" id="o-1"/>
                    <outlet property="secret" destination="l-1" id="o-2"/>
                </connections>
            </view>
            <view contentMode="scaleToFill" id="v-2" customClass="Holder" customModule="Kit">
                <rect key="frame" x="0" y="0" width="1" height="1"/>
                <connections>
                    <outlet property="label" destination="l-1" id="o-3"/>
                </connections>
            </view>
            """), name: "Elsewhere.xib")]
        let files = Generator.generate([], options: options)
        let keyValues = try #require(files.first { $0.fileName == "KitFilesKeyValues.swift" })
        let code = keyValues.contents
        #expect(code.contains("case (let o as Tile, \"shown\"): o.shown = IBRuntime.keyValue(value)"))
        #expect(code.contains("case (let o as Tile, \"mood\"): o.mood = IBRuntime.keyValue(value)"))
        // A generic class can't be cast to without its parameters.
        #expect(!code.contains("as Holder"))
        #expect(keyValues.warnings.contains { $0.contains("Holder is generic") })
        // A file's own member can't be named from the generated file.
        #expect(!code.contains("\"secret\""))
        #expect(keyValues.warnings.contains { $0.contains("Tile.secret can't be set from another file") })
        // Key-value coding can't set a member that isn't @objc on iOS either.
        #expect(!code.contains("\"tone\""))
    }

    @Test func aTableCellsCustomContentViewIsMadeOfItsClass() throws {
        let file = try generate("""
            <tableViewCell contentMode="scaleToFill" id="c-1">
                <rect key="frame" x="0.0" y="0.0" width="320" height="44"/>
                <tableViewCellContentView key="contentView" opaque="NO" contentMode="center" tableViewCell="c-1" id="cv-1" \
            customClass="Backdrop" customModule="App" customModuleProvider="target">
                    <rect key="frame" x="0.0" y="0.0" width="320" height="44"/>
                    <userDefinedRuntimeAttributes>
                        <userDefinedRuntimeAttribute type="boolean" keyPath="glows" value="YES"/>
                    </userDefinedRuntimeAttributes>
                </tableViewCellContentView>
            </tableViewCell>
            """, indexedOptions(sources: ["App": "class Backdrop: UIView { @IBInspectable var glows: Bool = false }"]))
        // As iOS decodes it: a Backdrop, which the cell uses as its content view.
        #expect(file.contents.contains("let o_cv_1 = IBRuntime.contentView(IBRuntime.make(Backdrop.self, loader.coder()), of: o_c_1)"))
        #expect(file.contents.contains("o_cv_1.glows = true"))
        #expect(file.warnings.isEmpty, "\(file.warnings)")
    }

    @Test func privateMembersOfTheModulesOwnClassesAreReported() throws {
        let file = try generate("""
            <view contentMode="scaleToFill" id="v-1" customClass="Card" customModule="App" customModuleProvider="target">
                <rect key="frame" x="0" y="0" width="1" height="1"/>
                <subviews>
                    <label opaque="NO" text="1" id="l-1"><rect key="frame" x="0" y="0" width="1" height="1"/></label>
                </subviews>
                <connections>
                    <outlet property="heading" destination="l-1" id="o-1"/>
                </connections>
            </view>
            """, indexedOptions(sources: ["App": "class Card: UIView { @IBOutlet private weak var heading: UILabel? }"]))
        // Generated in another file of the module, the assignment only compiles once it's internal.
        #expect(file.contents.contains(".heading = IBRuntime.cast(o_l_1, connection: "))
        #expect(file.warnings.contains { $0.contains("Card.heading is private: make it internal") })
    }

    // MARK: Outlets of a subclass, cell content views and constraints

    private static let promotionSource = """
        class Owner: NSObject { weak var detail: FancyLabel?; weak var same: BaseLabel?; func act() {} }
        class BaseLabel: UILabel {}
        class FancyLabel: BaseLabel {}
        """

    @Test func anOutletOfASubclassMakesTheViewOfThatClass() throws {
        let objects = """
            <placeholder placeholderIdentifier="IBFilesOwner" id="-1" customClass="Owner">
                <connections>
                    <outlet property="detail" destination="l-1" id="o-1"/>
                    <outlet property="same" destination="l-2" id="o-2"/>
                </connections>
            </placeholder>
            <view contentMode="scaleToFill" id="v-1">
                <subviews>
                    <label text="Label" id="l-1" customClass="BaseLabel"/>
                    <label text="Label" id="l-2" customClass="BaseLabel"/>
                </subviews>
            </view>
            """
        let doc = try document("""
            <?xml version="1.0" encoding="UTF-8"?>
            <document type="com.apple.InterfaceBuilder3.CocoaTouch.XIB" version="3.0" toolsVersion="22000" targetRuntime="iOS.CocoaTouch">
                <objects>\(objects)</objects>
            </document>
            """, name: "Nib.xib")
        let file = Generator.generate([doc], options: indexedOptions(sources: ["App": Self.promotionSource]))[0]
        #expect(file.contents.contains("let o_l_1 = IBRuntime.make(FancyLabel.self, o_l_1_coder)"))
        #expect(file.contents.contains("let o_l_2 = IBRuntime.make(BaseLabel.self, o_l_2_coder)"))
        #expect(file.contents.contains("owner?.detail = IBRuntime.cast(o_l_1_awake, connection: \"Nib.xib: outlet detail of Owner\")"))
        #expect(file.warnings == ["Nib.xib: outlet detail of Owner: BaseLabel promoted to FancyLabel"])
    }

    @Test func anOutletOfAnUnrelatedClassIsntPromoted() throws {
        let file = try generate("""
            <view contentMode="scaleToFill" id="v-1" customClass="Card">
                <subviews><label text="Label" id="l-1"/></subviews>
                <connections><outlet property="badge" destination="l-1" id="o-1"/></connections>
            </view>
            """, indexedOptions(sources: ["App": "class Card: UIView { weak var badge: Badge? }\nclass Badge: UIView {}"]))
        #expect(file.contents.contains("let o_l_1 = IBRuntime.make(UILabel.self, loader.coder())"))
        #expect(!file.warnings.contains { $0.contains("promoted") })
    }

    @Test func aCellsCustomContentViewIsMadeOfItsClass() throws {
        let file = try generate("""
            <collectionViewCell contentMode="center" id="c-1" customClass="Cell">
                <collectionViewCellContentView key="contentView" contentMode="center" id="cv-1" customClass="Bordered">
                    <userDefinedRuntimeAttributes>
                        <userDefinedRuntimeAttribute type="number" keyPath="borderWidth"><real key="value" value="1"/></userDefinedRuntimeAttribute>
                    </userDefinedRuntimeAttributes>
                </collectionViewCellContentView>
                <connections><outlet property="background" destination="cv-1" id="o-1"/></connections>
            </collectionViewCell>
            """, indexedOptions(sources: ["App": """
                class Cell: UICollectionViewCell { weak var background: Bordered? }
                class Bordered: UIView { @IBInspectable var borderWidth: CGFloat = 0 }
                """]))
        #expect(file.contents.contains("let o_cv_1 = IBRuntime.contentView(IBRuntime.make(Bordered.self, loader.coder()), of: o_c_1)"))
        #expect(file.contents.contains("o_cv_1.borderWidth = 1"))
        #expect(file.contents.contains("loader.awakeFromNib([o_c_1_awake, o_cv_1])"))
        #expect(!file.warnings.contains { $0.contains("isn't used") })
    }

    @Test func aCellsConstraintsToItselfMoveToItsContentView() throws {
        let file = Generator.generate([try document(xib("""
            <collectionViewCell contentMode="center" id="c-1">
                <view key="contentView" contentMode="center">
                    <subviews><view translatesAutoresizingMaskIntoConstraints="NO" id="s-1"/></subviews>
                </view>
                <constraints>
                    <constraint firstItem="s-1" firstAttribute="leading" secondItem="c-1" secondAttribute="leading" id="k-1"/>
                    <constraint firstAttribute="bottom" secondItem="s-1" secondAttribute="bottom" constant="4" id="k-2"/>
                    <constraint firstAttribute="height" constant="36" id="k-3"/>
                </constraints>
            </collectionViewCell>
            """))], options: GeneratorOptions())[0]
        let code = file.contents
        #expect(code.contains("NSLayoutConstraint(item: o_s_1, attribute: .leading, relatedBy: .equal, toItem: o_c_1.contentView, attribute: .leading, multiplier: 1, constant: 0)"))
        #expect(code.contains("o_c_1.contentView.addConstraint(c_k_1)"))
        #expect(code.contains("NSLayoutConstraint(item: o_c_1.contentView, attribute: .bottom, relatedBy: .equal, toItem: o_s_1, attribute: .bottom, multiplier: 1, constant: 4)"))
        #expect(code.contains("o_c_1.contentView.addConstraint(c_k_2)"))
        // The cell's own size stays the cell's.
        #expect(code.contains("o_c_1.addConstraint(c_k_3)"))
    }
}

struct InspectableStripperTests {
    @Test func privateInspectablePropertiesBecomeInternal() {
        let source = """
            class Label: UILabel {
                @IBInspectable private var tokenName: String? { get { nil } set {} }
                @IBInspectable public private(set) var showsCountry: Bool = true
                @IBInspectable var plain: Bool = false
                private var notInspectable = 0
            }
            """
        let result = OutletStripper.rewrite(source)
        #expect(result.text.contains("    @IBInspectable var tokenName: String?"))
        #expect(result.text.contains("    @IBInspectable public var showsCountry: Bool = true"))
        #expect(result.text.contains("    @IBInspectable var plain: Bool = false"))
        #expect(result.text.contains("    private var notInspectable = 0"))
        #expect(result.madeInternal == 2)
        #expect(result.outlets == 0)
        // Nothing of an inspectable is iOS-only, so shared code keeps the attribute where it was.
        #expect(OutletStripper.rewrite(source, keepingAttributesIf: "_runtime(_ObjC)").text == result.text)
    }
}

/// The `ibcodegen` that `swift test` builds beside the tests. On Linux the tests run from an executable in the
/// build folder; on macOS a toolchain helper runs them, and the arguments it gets name the `.xctest` bundle's
/// executable there (`<products>/IBCodegenTests.xctest/Contents/MacOS/IBCodegenTests`).
private let ibcodegenBinary: URL? = {
    let starts = CommandLine.arguments.filter { $0.hasPrefix("/") }.map { URL(fileURLWithPath: $0).deletingLastPathComponent() }
    for start in starts {
        var dir = start
        for _ in 0..<4 {
            let candidate = dir.appendingPathComponent("ibcodegen")
            if FileManager.default.isExecutableFile(atPath: candidate.path) { return candidate }
            dir.deleteLastPathComponent()
        }
    }
    return nil
}()

private struct ToolNotBuilt: Error, CustomStringConvertible {
    var description: String { "ibcodegen isn't built beside the tests" }
}

extension IndexedGeneratorTests {
    /// Runs `ibcodegen` and returns its exit status.
    private func ibcodegen(_ arguments: [String]) throws -> Int32 {
        let process = Process()
        guard let binary = ibcodegenBinary else { throw ToolNotBuilt() }
        process.executableURL = binary
        process.arguments = arguments
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        return process.terminationStatus
    }

    private func contents(of folder: String) throws -> String {
        try FileManager.default.contentsOfDirectory(atPath: folder).sorted()
            .map { try String(contentsOfFile: folder + "/" + $0, encoding: .utf8) }.joined(separator: "\n")
    }

    @Test func theCommandLineReadsEachModulesSourceAndOtherModulesDocuments() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("ibcodegen-cli-\(UUID().uuidString)").path
        defer { try? FileManager.default.removeItem(atPath: root) }
        func write(_ text: String, _ path: String) throws {
            try FileManager.default.createDirectory(atPath: root + "/" + (path as NSString).deletingLastPathComponent,
                                                    withIntermediateDirectories: true)
            try text.write(toFile: root + "/" + path, atomically: true, encoding: .utf8)
        }
        try write(frameworkSource, "UIKit/UIKit.swift")
        try write(Self.kitSource, "Kit/Slot.swift")
        try write("", "App/App.swift")
        try write(xib(Self.crossModuleDocument), "App/Elsewhere.xib")
        try write(xib("""
            <view contentMode="scaleToFill" id="v-9">
                <rect key="frame" x="0" y="0" width="1" height="1"/>
                <userDefinedRuntimeAttributes>
                    <userDefinedRuntimeAttribute type="number" keyPath="bevelDepth"><real key="value" value="4"/></userDefinedRuntimeAttribute>
                </userDefinedRuntimeAttributes>
            </view>
            """), "App/Plain.xib")

        // App's generation, with each module's source named by `<module>=<path>`.
        #expect(try ibcodegen(["generate", "--output", root + "/out-app", "--module", "App", "--import", "Kit",
                               "--swift-sources", "App=" + root + "/App", "--swift-sources", "Kit=" + root + "/Kit",
                               "--framework-sources", "UIKit=" + root + "/UIKit", root + "/App"]) == 0)
        let app = try contents(of: root + "/out-app")
        #expect(app.contains("IBRuntime.setValue(o_l_1, forKey: \"timeLabel\", of: o_v_1_awake)"))
        #expect(app.contains("IBRuntime.make(className: \"Kit.Hidden\", UIView.self, o_v_2_coder)"))
        // With the framework's source read, a key path no UIView has is left out, as iOS can't set it either.
        #expect(!app.contains("bevelDepth"))

        // Kit's generation registers what App's document connects to Kit's classes.
        #expect(try ibcodegen(["generate", "--output", root + "/out-kit", "--module", "Kit", "--namespace", "KitFiles",
                               "--swift-sources", root + "/Kit", "--framework-sources", "UIKit=" + root + "/UIKit",
                               "--key-value-documents", root + "/App"]) == 0)
        let keyValues = try String(contentsOfFile: root + "/out-kit/KitFilesKeyValues.swift", encoding: .utf8)
        #expect(keyValues.contains("case (let o as Slot, \"tapped:\"): o.tapped(IBRuntime.cast(sender))"))
        #expect(try contents(of: root + "/out-kit").contains("IBRuntime.registerKeyValueCoding(module: \"Kit\""))

        // A framework's source needs its module's name.
        #expect(try ibcodegen(["generate", "--output", root + "/out-bad", "--framework-sources", root + "/UIKit"]) != 0)
    }
}

/// Members marked unavailable on Android can't be used by code built for it, so the generator leaves them out.
struct UnavailableOnAndroidTests {
    private static let kitFramework = """
        open class UIView: NSObject {
            @available(Android, unavailable, message: "Not available on Android: no such hardware (here)")
            open var glowIntensity: CGFloat = 0
            open var clipsToBounds = false
        }
        @available(Android, unavailable, message: "Not available on Android: gone")
        extension UIView { open var ancientFlag: Bool { get { false } set {} } }
        open class UILabel: UIView { open var text: String? }
        open class UIViewController: NSObject { open var view: UIView! }
        """

    @Test func theIndexReadsTheAttribute() {
        var index = SwiftIndex()
        index.add(Self.kitFramework, module: "UIKit", framework: true)
        index.add("""
            class Panel: UIView {
                @available(Android, unavailable)
                func pulse(_ sender: Any) {}
                @available(Android, unavailable) func twice() {}
                func twice(_ n: Int) {}
                @available(iOS, unavailable) var phoneless = 0
            }
            """, module: "App")
        guard case .found(let glow, _) = index.member("glowIntensity", ofClass: "Panel", in: "App"),
              case .found(let clips, _) = index.member("clipsToBounds", ofClass: "Panel", in: "App"),
              case .found(let ancient, _) = index.member("ancientFlag", ofClass: "Panel", in: "App"),
              case .found(let pulse, _) = index.member("pulse", ofClass: "Panel", in: "App"),
              case .found(let twice, _) = index.member("twice", ofClass: "Panel", in: "App"),
              case .found(let phoneless, _) = index.member("phoneless", ofClass: "Panel", in: "App") else {
            Issue.record("members aren't found")
            return
        }
        #expect(glow.isUnavailableOnAndroid)
        #expect(!clips.isUnavailableOnAndroid)
        #expect(ancient.isUnavailableOnAndroid)   // through its extension
        #expect(pulse.isUnavailableOnAndroid)
        #expect(!twice.isUnavailableOnAndroid)    // an overload Android has
        #expect(!phoneless.isUnavailableOnAndroid)
    }

    @Test func outletsActionsAndPropertiesOfUnavailableMembersAreLeftOut() throws {
        var options = GeneratorOptions()
        options.moduleName = "App"
        options.index.add(Self.kitFramework, module: "UIKit", framework: true)
        let app = """
            class Panel: UIView {
                @IBOutlet var caption: UILabel!
                @available(Android, unavailable, message: "Not available on Android: no sensor")
                @IBOutlet var sensorLabel: UILabel!
                @available(Android, unavailable)
                @IBAction func calibrate(_ sender: Any) {}
                @IBInspectable var tone: Int = 0
                @available(Android, unavailable) @IBInspectable var shimmer: Int = 0
            }
            """
        options.index.add(app, module: "App")
        options.actions.scan(app)
        let file = Generator.generate([try document(xib("""
            <view contentMode="scaleToFill" id="v-1" customClass="Panel" customModule="App" customModuleProvider="target">
                <rect key="frame" x="0" y="0" width="1" height="1"/>
                <subviews>
                    <label opaque="NO" text="Hi" id="l-1"><rect key="frame" x="0" y="0" width="1" height="1"/></label>
                    <button opaque="NO" contentHorizontalAlignment="center" contentVerticalAlignment="center" buttonType="system" id="b-1">
                        <rect key="frame" x="0" y="0" width="1" height="1"/>
                        <connections>
                            <action selector="calibrate:" destination="v-1" eventType="touchUpInside" id="a-1"/>
                        </connections>
                    </button>
                </subviews>
                <userDefinedRuntimeAttributes>
                    <userDefinedRuntimeAttribute type="number" keyPath="tone"><integer key="value" value="2"/></userDefinedRuntimeAttribute>
                    <userDefinedRuntimeAttribute type="number" keyPath="shimmer"><integer key="value" value="3"/></userDefinedRuntimeAttribute>
                    <userDefinedRuntimeAttribute type="number" keyPath="glowIntensity"><real key="value" value="1"/></userDefinedRuntimeAttribute>
                </userDefinedRuntimeAttributes>
                <connections>
                    <outlet property="caption" destination="l-1" id="o-1"/>
                    <outlet property="sensorLabel" destination="l-1" id="o-2"/>
                </connections>
            </view>
            """))], options: options)[0]
        let code = file.contents
        #expect(code.contains(".caption = "))
        #expect(!code.contains("sensorLabel"))
        #expect(!code.contains("calibrate"))
        #expect(code.contains(".tone = 2"))
        #expect(!code.contains("shimmer"))
        #expect(!code.contains("glowIntensity"))
        #expect(code.contains(".clipsToBounds = ") || !code.contains("clipsToBounds"))
        #expect(file.warnings.contains { $0.contains("'sensorLabel' is left out") && $0.contains("unavailable on Android") })
        #expect(file.warnings.contains { $0.contains("calibrate") && $0.contains("unavailable on Android") })
        #expect(file.warnings.contains { $0.contains("'shimmer' is left out") && $0.contains("unavailable on Android") })
        #expect(file.warnings.contains { $0.contains("'glowIntensity' is left out") && $0.contains("UIView.glowIntensity is unavailable on Android") })
    }

    @Test func documentPropertiesOfUnavailableMembersAreLeftOut() throws {
        var options = GeneratorOptions()
        options.moduleName = "App"
        options.index.add("""
            open class UIView: NSObject {
                @available(Android, unavailable, message: "Not available on Android: gone")
                open var clipsToBounds = false
                open var alpha: CGFloat = 1
            }
            """, module: "UIKit", framework: true)
        let file = Generator.generate([try document(xib("""
            <view contentMode="scaleToFill" clipsSubviews="YES" alpha="0.5" id="v-1">
                <rect key="frame" x="0" y="0" width="1" height="1"/>
            </view>
            """))], options: options)[0]
        #expect(!file.contents.contains("clipsToBounds"))
        #expect(file.contents.contains(".alpha = 0.5"))
        #expect(file.warnings.contains { $0.contains("'clipsToBounds' of UIView is left out") })
    }

    @Test func keyValueCodingLeavesOutUnavailableMembers() throws {
        let kit = """
            public final class Slot: UIView {
                weak var timeLabel: UILabel?
                @available(Android, unavailable) weak var gaugeLabel: UILabel?
            }
            """
        var options = GeneratorOptions()
        options.moduleName = "Kit"
        options.namespace = "KitFiles"
        options.index.add(Self.kitFramework, module: "UIKit", framework: true)
        options.index.add("", module: "App")
        options.index.add(kit, module: "Kit")
        options.keyValueDocuments = [try document(xib("""
            <view contentMode="scaleToFill" id="v-1" customClass="Slot" customModule="Kit">
                <rect key="frame" x="0" y="0" width="1" height="1"/>
                <subviews>
                    <label opaque="NO" text="9:00" id="l-1"><rect key="frame" x="0" y="0" width="1" height="1"/></label>
                </subviews>
                <connections>
                    <outlet property="timeLabel" destination="l-1" id="o-1"/>
                    <outlet property="gaugeLabel" destination="l-1" id="o-2"/>
                </connections>
            </view>
            """), name: "Elsewhere.xib")]
        let files = Generator.generate([], options: options)
        let keyValues = try #require(files.first { $0.fileName == "KitFilesKeyValues.swift" })
        #expect(keyValues.contents.contains("\"timeLabel\""))
        #expect(!keyValues.contents.contains("gaugeLabel"))
        #expect(keyValues.warnings.contains { $0.contains("Slot.gaugeLabel is unavailable on Android") })
    }
}
