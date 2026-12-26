// Expansion tests for `#Selector`: the names must be the ones the Swift compiler gives `@objc` members.
import ObjectiveCMacrosCore
import SwiftSyntaxMacros
import SwiftSyntaxMacrosTestSupport
import XCTest

final class SelectorMacroTests: XCTestCase {
    let macros: [String: Macro.Type] = ["Selector": SelectorMacro.self]

    func assertSelector(_ argument: String, _ name: String, file: StaticString = #filePath, line: UInt = #line) {
        assertMacroExpansion(
            "#Selector(\(argument))", expandedSource: "Selector(\"\(name)\")", macros: macros, file: file, line: line
        )
    }

    func testMethodReferences() {
        assertSelector("close", "close")
        assertSelector("self.close", "close")
        assertSelector("handleTap(_:)", "handleTap:")
        assertSelector("Self.handleTap(_:)", "handleTap:")
        assertSelector("MyType.handleTap(_:with:)", "handleTap:with:")
        assertSelector("Module.MyType.update(bar:)", "updateWithBar:")
        assertSelector("view.layoutIfNeeded", "layoutIfNeeded")
        assertSelector("(handleTap(_:))", "handleTap:")
        assertSelector("handleTap(_:) as (Int) -> Void", "handleTap:")
        assertSelector("MyType.init(frame:)", "initWithFrame:")
        assertSelector("`default`", "default")
        assertSelector("move(_:_:)", "move::")
    }

    func testFirstLabels() {
        // Labels that start with a preposition drop "With".
        assertSelector("move(to:)", "moveTo:")
        assertSelector("insert(at:animated:)", "insertAt:animated:")
        assertSelector("value(forKey:)", "valueForKey:")
        assertSelector("load(for_x:)", "loadFor_x:")
        assertSelector("view(inSection:)", "viewInSection:")
        assertSelector("make(Into:)", "makeInto:")
        // Others get "With" and a capital.
        assertSelector("update(bar:)", "updateWithBar:")
        assertSelector("update(animated:)", "updateWithAnimated:")
        assertSelector("show(information:)", "showWithInformation:")
        assertSelector("open(url:)", "openWithUrl:")
        assertSelector("open(URL:)", "openWithURL:")
        assertSelector("open(URLFor:)", "openWithURLFor:")
        assertSelector("run(iOS:)", "runWithIOS:")
        assertSelector("run(withx:)", "runWithWithx:")
        assertSelector("run(_for:)", "runWith_for:")
        assertSelector("run(about:)", "runWithAbout:")
        assertSelector("run(onto:)", "runWithOnto:")
    }

    func testBaseNamesEndingInAPreposition() {
        // A base name whose last word is a preposition drops "With" too.
        assertSelector("scrollTo(index:)", "scrollToIndex:")
        assertSelector("configureWith(model:)", "configureWithModel:")
        assertSelector("lookupFor(key:)", "lookupForKey:")
        assertSelector("reloadOn(change:)", "reloadOnChange:")
        assertSelector("moveFrom(point:)", "moveFromPoint:")
        assertSelector("showAt(x:y:)", "showAtX:y:")
        assertSelector("handleTapWith(sender:)", "handleTapWithSender:")
        assertSelector("scrollTo(_:)", "scrollTo:")
        assertSelector("scroll_to(value:)", "scroll_toValue:")
        // Only the last word counts. (These and the ones above were checked on Xcode's compiler.)
        assertSelector("scrollToTop(animated:)", "scrollToTopWithAnimated:")
        assertSelector("loadURL(path:)", "loadURLWithPath:")
        assertSelector("Into(value:)", "IntoValue:")
        assertSelector("pinto(value:)", "pintoWithValue:")
    }

    func testProperties() {
        assertMacroExpansion("#Selector(getter: title)", expandedSource: #"Selector("title")"#, macros: macros)
        assertMacroExpansion("#Selector(getter: self.isOn)", expandedSource: #"Selector("isOn")"#, macros: macros)
        assertMacroExpansion(#"#Selector(getter: \MyCell.contentView)"#, expandedSource: #"Selector("contentView")"#, macros: macros)
        assertMacroExpansion("#Selector(setter: title)", expandedSource: #"Selector("setTitle:")"#, macros: macros)
        assertMacroExpansion("#Selector(setter: self.isOn)", expandedSource: #"Selector("setIsOn:")"#, macros: macros)
        assertMacroExpansion("#Selector(setter: uRL)", expandedSource: #"Selector("setURL:")"#, macros: macros)
        assertMacroExpansion("#Selector(setter: _private)", expandedSource: #"Selector("set_private:")"#, macros: macros)
    }

    func testRejectsOtherExpressions() {
        assertMacroExpansion(
            #"#Selector("close")"#,
            expandedSource: #"#Selector("close")"#,
            diagnostics: [
                DiagnosticSpec(
                    message: "#Selector needs a method reference, such as handleTap(_:), self.close or MyType.update(with:)",
                    line: 1, column: 11
                )
            ],
            macros: macros
        )
        assertMacroExpansion(
            "#Selector(getter: title(_:))",
            expandedSource: "#Selector(getter: title(_:))",
            diagnostics: [
                DiagnosticSpec(
                    message: "#Selector(getter:) and #Selector(setter:) need a property name, such as title, self.title or \\MyType.title",
                    line: 1, column: 19
                )
            ],
            macros: macros
        )
    }
}
