// Expansion test for `#bundle`: SwiftPM's resource bundle when the target has one, else the main bundle.
import SwiftSyntaxMacros
import SwiftSyntaxMacrosTestSupport
import UIKitFoundationShimsMacrosCore
import XCTest

final class BundleMacroTests: XCTestCase {
    func testBundleIsModuleBundleOrMainBundle() {
        assertMacroExpansion(
            """
            let bundle = #bundle
            """,
            expandedSource: """
                let bundle = { () -> Foundation.Bundle in
                    #if SWIFT_MODULE_RESOURCE_BUNDLE_AVAILABLE
                        return Foundation.Bundle.module
                    #else
                        return Foundation.Bundle.main
                    #endif
                }()
                """,
            macros: ["bundle": BundleMacro.self]
        )
    }
}
