import Foundation
import Testing
import UIKitPlatform
@testable import SwiftUI
@testable import UIKit
@testable import QuartzCore

private struct WelcomeApp: App {
    var body: some Scene {
        WindowGroup { Text("Welcome") }
    }
}

private struct SamplePreviewModifier: PreviewModifier {
    func body(content: Content, context: Void) -> some View {
        VStack { Text("Sample"); content }
    }
}

private struct Swatch: ShapeStyle, View {
    typealias Body = _ShapeView<Rectangle, Swatch>
    func resolve(in environment: EnvironmentValues) -> Color { .blue }
}

extension SwiftUISharedStateTests {
    @MainActor @Suite struct LaunchPreviewJourneyTests {
        @Test func launchWithLegacyArgumentsThenOpenSwiftUIWindow() throws {
            let previous = Platforms.current
            let host = _AppHost.current
            let app = UIApplication._shared
            let dirty = CALayer.onDirty
            let previousType = _SwiftUIAppRunner.appType
            let previousApp = _SwiftUIAppRunner.app
            defer {
                _SwiftUIAppRunner.appType = previousType
                _SwiftUIAppRunner.app = previousApp
                Platforms.current = previous
                UIApplication._shared = app
                _AppHost.current = host
                CALayer.onDirty = dirty
            }
            let platform = HeadlessPlatform()
            platform.rendersFrames = false
            Platforms.current = platform
            var argument: CChar = 0
            let result = withUnsafeMutablePointer(to: &argument) { string in
                var first = string
                return UIApplicationMain(1, &first, nil, nil)
            }
            #expect(result == 0)
            let initial = try #require(UIApplication._shared)
            #expect(initial.delegate == nil && platform.client != nil)
            _SwiftUIAppRunner.app = nil
            WelcomeApp.main()
            #expect(UIApplication._shared !== initial)
            #expect(_SwiftUIAppRunner.app is WelcomeApp)
            #expect(UIApplication.shared.windows.contains { $0.rootViewController != nil })
        }

        @Test func previewOptionsPreserveTheOriginalView() async throws {
            let device: PreviewDevice = "Small"
            #expect(device.rawValue == PreviewDevice(rawValue: "Small").rawValue)
            let modifier = SamplePreviewModifier()
            let context: Void = try await SamplePreviewModifier.makeSharedContext()
            let _: DeveloperToolsSupport.PreviewTrait<Preview.ViewTraits> = .modifier(modifier)
            let preview = modifier.body(content: PreviewModifierContent(), context: context)
                .previewLayout(.sizeThatFits)
                .previewDevice(device)
                .previewDisplayName("Example")
                .previewInterfaceOrientation(.landscapeLeft)
            let hosted = Hosted(preview)
            await hosted.settle()
            #expect(hosted.texts == ["Sample"])
        }

        @Test func windowOptionsAndSymbolTransition() async {
            let content = PresentedWindowContent<Int, Text> { Text("Receipt") }
            let transition: SymbolEffectTransition = .symbolEffect(.automatic, options: .default)
            #expect(SymbolEffectTransition.properties.hasMotion)
            let hosted = Hosted(AnyTransition(transition)._apply(to: content, phase: .identity))
            await hosted.settle()
            #expect(hosted.texts.contains("Receipt"))
            let commands: EmptyCommands = CommandsBuilder.buildBlock()
            _ = WindowGroup { content }.commands { commands }
            WindowResizability.automatic = .contentSize
            WindowResizability.contentSize = .contentMinSize
            WindowResizability.contentMinSize = .automatic
            #expect(WindowResizability.automatic.raw == 0)
            #expect(WindowResizability.contentSize.raw == 1)
            #expect(WindowResizability.contentMinSize.raw == 2)
            let swatch = Swatch().body
            #expect(swatch.style.resolve(in: EnvironmentValues()) == .blue)
        }
    }
}
