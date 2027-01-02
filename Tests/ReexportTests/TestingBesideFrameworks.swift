// lint-allow: description: checks which module's type the name resolves to.
// Testing beside plain imports of modules named like Apple's CoreGraphics, UIKit and Core Image: Swift Testing's
// cross-import overlays for them (`_Testing_UIKit`, …) are AndroidKit's empty stand-ins here. Without them this
// file fails to build with "no such module '_Testing_CoreGraphics'".
import CoreImage
import Messages
import Testing
import UIKit

@Suite struct TestingBesideFrameworksTests {
    @Test func plainImportsBuildBesideTesting() {
        let size = CGSize(width: 2, height: 3)
        #expect(size.width * size.height == 6)
        #expect(CIColor(red: 1, green: 0, blue: 0).red == 1)
        #expect(String(describing: MSMessage.self) == "MSMessage")
    }
}
