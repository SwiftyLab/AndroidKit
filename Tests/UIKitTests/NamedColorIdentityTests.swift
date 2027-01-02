import Testing
import UIKit

/// Each named color is a single object, so a dynamic one equals itself wherever it's read, as on iOS.
@MainActor @Suite struct NamedColorIdentityTests {
    @Test func namedColorsAreTheSameObjectEachTime() {
        let colors: [() -> UIColor] = [
            { .systemRed }, { .systemBlue }, { .systemGray2 }, { .systemMint }, { .label }, { .secondaryLabel },
            { .systemBackground }, { .systemGroupedBackground }, { .separator }, { .systemFill }, { .link },
            { .placeholderText }, { .tintColor }, { .red }, { .black }, { .clear }, { .white }, { .lightText },
        ]
        for color in colors {
            #expect(color() === color() && color() == color())
        }
    }

    @Test func aDynamicColorDiffersFromAnotherWithTheSameLook() {
        let resolved = UIColor.systemRed.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
        #expect(UIColor.systemRed != resolved)
        let first = UIColor { _ in .red }
        let second = UIColor { _ in .red }
        #expect(first != second && first == first)
    }
}
