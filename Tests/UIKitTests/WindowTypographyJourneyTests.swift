import CoreText
import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct WindowTypographyJourneyTests {
        @Test func appearanceKeepsItsFontWhenCopiedThroughFoundation() throws {
            let font = CTFont(.label, size: 18)
            let equivalent = CTFont(.label, size: 18)
            #expect(font.isEqual(equivalent))
            #expect(font.hash == equivalent.hash)
            let item = UIBarButtonItemAppearance()
            item.normal.titleTextAttributes = [.font: font]
            let object: NSObject = item
            let copied = try #require(object.copy() as? UIBarButtonItemAppearance)
            item.configureWithDefault(for: .plain)
            #expect(copied !== item && item.normal.titleTextAttributes.isEmpty)
            #expect(copied.normal.titleTextAttributes[.font] as? CTFont === font)
        }

        @Test func windowConversionsIncludeTheScreenOffsetWhenTheSourceIsAbsent() {
            let origin = UIWindow(frame: CGRect(x: 5, y: 10, width: 120, height: 160))
            let destination = UIWindow(frame: CGRect(x: 40, y: 30, width: 120, height: 160))
            let ticket = CGRect(x: 50, y: 80, width: 36, height: 24)
            let convertPoint: (CGPoint, UIWindow?) -> CGPoint = destination.convert(_:from:)
            let convertRect: (CGRect, UIWindow?) -> CGRect = destination.convert(_:from:)
            #expect(convertPoint(ticket.origin, nil) == CGPoint(x: 10, y: 50))
            #expect(convertPoint(ticket.origin, origin) == CGPoint(x: 15, y: 60))
            #expect(convertRect(ticket, nil) == ticket.offsetBy(dx: -40, dy: -30))
            #expect(convertRect(ticket, origin) == ticket.offsetBy(dx: -35, dy: -20))
        }
    }
}
