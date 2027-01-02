import PassKit
import Testing
import UIKit

extension SharedStateTests {
@MainActor @Suite struct IdentityButtonJourneyTests {
    @Test func roundingAndHighlightingPreserveTheOutlinedVerificationButtonLabel() throws {
        let button = PKIdentityButton(label: .verifyAge, style: .blackOutline)
        let title = try #require(button.subviews.compactMap { $0 as? UILabel }.first)
        button.frame = CGRect(origin: .zero, size: button.intrinsicContentSize)
        button.layoutIfNeeded()
        #expect(title.frame == button.bounds && title.text == button.accessibilityLabel)
        #expect(button.layer.cornerRadius == 4 && button.layer.borderWidth == 1)
        button.cornerRadius = button.bounds.height / 2
        button.isHighlighted = true
        #expect(button.layer.cornerRadius == button.bounds.height / 2 && title.alpha == 0.5)
        button.cornerRadius = 0
        button.isHighlighted = false
        #expect(button.layer.cornerRadius == 0 && title.alpha == 1 && button.layer.borderWidth == 1)
    }
}
}
