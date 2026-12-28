import Foundation
import Testing
import TextEngine
import UIKitPlatform
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct TraitAndTextContentBoundaryTests {
        private struct ForeignTraits: UIMutableTraits {
            private var entries: [ObjectIdentifier: Any] = [:]
            subscript<T: UITraitDefinition>(_ trait: T.Type) -> T.Value {
                get { entries[ObjectIdentifier(trait)] as? T.Value ?? trait.defaultValue }
                set { entries[ObjectIdentifier(trait)] = newValue }
            }
        }

        @Test func replacingTraitStorageNeverLeaksTheForeignValuesIntoTheBaseCollection() {
            var custom = ForeignTraits()
            custom.displayScale = 4
            #expect(custom.displayScale == 4)
            let fresh = UITraitCollection(mutations: { $0 = custom })
            #expect(fresh.displayScale == UITraitCollection().displayScale)
            let original = UITraitCollection(displayScale: 3)
            let modified = original.modifyingTraits { $0 = custom }
            #expect(modified.displayScale == 3)
            var overrides = UITraitOverrides()
            overrides[UITraitResolvesNaturalAlignmentWithBaseWritingDirection.self] = nil
            #expect(!overrides.resolvesNaturalAlignmentWithBaseWritingDirection)
            overrides.resolvesNaturalAlignmentWithBaseWritingDirection = true
            #expect(overrides.resolvesNaturalAlignmentWithBaseWritingDirection)
            let absent: String? = nil
            #expect(!_traitValuesEqual(123, absent as Any))
        }

        @Test func detachedAnimationStillInheritsAndAppliesTrailingMarginResizing() {
            let saved = UIApplication._shared
            UIApplication._shared = nil
            defer { UIApplication._shared = saved }
            let outer = _UIViewAnimationContext(duration: 0.5, delay: 0, options: [.repeat, .autoreverse])
            let nested = _UIViewAnimationContext(duration: 0.1, delay: 0, options: [.layoutSubviews])
            nested.inherit(from: outer)
            #expect(nested.repeatCount.isInfinite && nested.autoreverses)
            #expect(nested.duration == 0.5)
            let host = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
            let item = UIView(frame: CGRect(x: 10, y: 12, width: 50, height: 18))
            item.autoresizingMask = [.flexibleRightMargin, .flexibleBottomMargin]
            host.addSubview(item)
            let before = item.frame
            nested.run { host.bounds.size = CGSize(width: 260, height: 270) }
            nested.finishBlock()
            #expect(item.frame == before)
            #expect(UIView.userInterfaceLayoutDirection(for: .unspecified) == .leftToRight)
            let zero = UIView(frame: .zero)
            #expect(zero.edgeInsets(for: .readableContent()) == zero.layoutMargins)
        }

        @Test func trackingOnlyAwayConstraintsActivatesAndReleasesThemAtTheEdge() {
            let owner = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 120))
            let guide = UITrackingLayoutGuide()
            owner.addLayoutGuide(guide)
            let rule = owner.heightAnchor.constraint(equalToConstant: 120)
            guide._solvedFrame = CGRect(x: 10, y: 10, width: 60, height: 20)
            guide.setConstraints([rule], activeWhenAwayFrom: .top)
            #expect(rule.isActive)
            guide._solvedFrame = CGRect(x: 10, y: 0, width: 60, height: 20)
            guide._updateTracking()
            #expect(!rule.isActive)
            guide.removeAllTrackedConstraints()
        }

        @Test func textServicesCanBeAbsentOrTemporarilyUnavailableWithoutInventingSuggestions() {
            useTestFonts()
            let previous = TextServices.override
            let platform = Platforms.current
            let languages = _InputModes.languages
            defer {
                TextServices.override = previous
                Platforms.current = platform
                _InputModes.languages = languages
            }
            TextServices.override = nil
            Platforms.current = nil
            _InputModes.languages = nil
            #expect(UITextChecker.availableLanguages.isEmpty)
            #expect(!_InputModes.active.isEmpty)
            let service = HeadlessTextServices()
            service.isAvailable = false
            TextServices.override = service
            let term = "railplatfom"
            let suggestions = UITextChecker().guesses(forWordRange: NSRange(location: 0, length: term.utf16.count),
                                                       in: term, language: "en_US")
            #expect(suggestions == [])
            let line = _TK2.emptyLine(for: NSAttributedString(string: "x"), at: 1)
            #expect(line.utf16Range == 1..<1 && line.height > 0)
            let editor = _TextEditor()
            editor.setText(NSAttributedString(string: "branch trunk"))
            editor.markedRange = NSRange(location: 0, length: 0)
            let words = _TextSpelling.candidateRanges(editor, typingAtCaret: false)
            #expect(words == [NSRange(location: 7, length: 5)])
        }

        private final class UntintedBar: UITabBar {
            override var tintColor: UIColor! {
                get { nil }
                set {}
            }
        }

        private final class StaticSymbol: UIImage, @unchecked Sendable {
            override var isSymbolImage: Bool { true }
            override func applyingSymbolConfiguration(_ configuration: UIImage.SymbolConfiguration) -> UIImage? { nil }
        }

        @Test func missingTintAndUnsupportedSymbolVariantsPreserveTheItemsOriginalImage() throws {
            useTestFonts()
            let image = StaticSymbol()
            let view = UIImageView(image: image)
            view.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 19)
            #expect(view.image === image)
            let bar = UntintedBar(frame: CGRect(x: 0, y: 0, width: 320, height: 60))
            let item = UITabBarItem(title: "Routes", image: nil, tag: 1)
            bar.items = [item]
            bar.selectedItem = item
            bar.layoutIfNeeded()
            let button = try #require(item._button)
            #expect(button.isSelected && button.titleLabel.text == "Routes")
            #expect(button.titleLabel.textColor != nil)
        }
    }
}
