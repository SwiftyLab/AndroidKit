// Foundation's `#bundle`: the bundle that holds the calling module's resources. iOS's SDK declares it in Foundation;
// Android's Foundation doesn't have it, so UIKitFoundationShims declares it and this implements it.
import SwiftSyntax
import SwiftSyntaxMacros

/// `#bundle`, as iOS expands it in a SwiftPM target: `Bundle.module` when the target has resources
/// (SwiftPM defines SWIFT_MODULE_RESOURCE_BUNDLE_AVAILABLE then). Otherwise it's `Bundle.main`, where iOS
/// looks the bundle up from the module's image and stops the build when SwiftPM says there's no resource bundle:
/// on Android an app is one library and its resources are packed into `Bundle.main` (see
/// docs/frameworks/README.md, "Bundle and resources"), so `Bundle.main` is the module's bundle, as `Bundle(for:)` gives
/// it.
public struct BundleMacro: ExpressionMacro {
    public static func expansion(
        of node: some FreestandingMacroExpansionSyntax,
        in context: some MacroExpansionContext
    ) -> ExprSyntax {
        """
        { () -> Foundation.Bundle in
        #if SWIFT_MODULE_RESOURCE_BUNDLE_AVAILABLE
            return Foundation.Bundle.module
        #else
            return Foundation.Bundle.main
        #endif
        }()
        """
    }
}
