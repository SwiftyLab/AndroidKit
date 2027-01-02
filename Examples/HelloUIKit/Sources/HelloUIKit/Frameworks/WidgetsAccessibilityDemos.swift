import UIKit

extension FrameworkDemo {
    /// This group's demos, listed on the Frameworks screen.
    @MainActor static var widgetsAccessibility: [FrameworkDemo] {
        [
            FrameworkDemo(title: "Widget timeline", subtitle: "WidgetKit: a provider's entries in each family") {
                WidgetTimelineDemoViewController()
            },
            FrameworkDemo(title: "Widget center and controls", subtitle: "WidgetKit: reloads, configurations, relevance") {
                WidgetCenterDemoViewController()
            },
            FrameworkDemo(title: "Accessibility settings", subtitle: "Accessibility: settings, announcements, Settings pages") {
                AccessibilitySettingsDemoViewController()
            },
            FrameworkDemo(title: "Braille translation", subtitle: "Accessibility: print to braille and back") {
                BrailleDemoViewController()
            },
            FrameworkDemo(title: "Charts, math and colors", subtitle: "Accessibility: descriptors and color names") {
                AccessibilityDescriptorsDemoViewController()
            },
        ]
    }
}
