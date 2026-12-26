import Accessibility
@testable import CoreGraphics
import Foundation
import Testing
import UIKitPlatform
@testable import SwiftUI
@testable import UIKit

@Animatable
private struct Wedge: Shape {
    var angle: CGFloat
    var inset: Double = 0
    @AnimatableIgnored var label = "wedge"

    func path(in rect: CGRect) -> Path { Path(rect.insetBy(dx: inset, dy: inset)) }
}

@Animatable
private struct Pulse {
    var radius: CGFloat
}

// A public type gets a public `animatableData`; views and modifiers get a nonisolated one.
@Animatable
public struct AnimatablePublicDisc: Shape {
    public var scale: CGFloat
    public func path(in rect: CGRect) -> Path { Path(rect) }
}

@Animatable
private struct AnimatableCounter: View {
    var value: Double
    var body: some View { Text("\(Int(value))") }
}

@Animatable
private struct AnimatableShake: ViewModifier {
    var amount: CGFloat
    func body(content: Content) -> some View { content.offset(x: amount) }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct MoreAPIsTests {
    private func pixel(_ image: CGImage, _ x: Int, _ y: Int) -> [Int] {
        let i = (y * image.bitmap.width + x) * 4
        return image.bitmap.pixels[i..<(i + 4)].map(Int.init)
    }

    // MARK: ImageRenderer

    @Test func imageRendererDrawsTheContentAtItsScale() throws {
        Platforms.current = HeadlessPlatform()
        let renderer = ImageRenderer(content: HStack(spacing: 0) {
            Color.red.frame(width: 10, height: 6)
            Color.blue.frame(width: 10, height: 6)
        })
        let oneX = try #require(renderer.cgImage)
        #expect(oneX.width == 20 && oneX.height == 6)
        renderer.scale = 2
        let image = try #require(renderer.uiImage)
        #expect(image.scale == 2)
        #expect(image.size == CGSize(width: 20, height: 6))
        let cg = try #require(image.cgImage)
        #expect(cg.width == 40 && cg.height == 12)
        let left = pixel(cg, 5, 6), right = pixel(cg, 35, 6)
        #expect(left[0] > 200 && left[2] < 80 && left[3] == 255)
        #expect(right[2] > 200 && right[0] < 80)
    }

    @Test func imageRendererUsesTheProposedSizeAndNotifies() throws {
        Platforms.current = HeadlessPlatform()
        let renderer = ImageRenderer(content: Color.green)
        #expect(renderer.cgImage?.width == 10)  // A color's ideal size for an unspecified proposal.
        var changes = 0
        let subscription = renderer.objectWillChange.sink { changes += 1 }
        renderer.proposedSize = ProposedViewSize(width: 30, height: 5)
        let image = try #require(renderer.cgImage)
        #expect(image.width == 30 && image.height == 5)
        #expect(changes == 1)
        subscription.cancel()
    }

    @Test func imageRendererRendersIntoAContext() throws {
        Platforms.current = HeadlessPlatform()
        let renderer = ImageRenderer(content: Color.red.frame(width: 8, height: 4))
        var size = CGSize.zero
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let drawn = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 4), format: format).image { context in
            renderer.render { renderedSize, draw in
                size = renderedSize
                draw(context.cgContext)
            }
        }
        #expect(size == CGSize(width: 8, height: 4))
        let p = pixel(try #require(drawn.cgImage), 4, 2)
        #expect(p[0] > 200 && p[3] == 255)
        #expect(ImageRenderer(content: EmptyView()).cgImage == nil)
    }

    // MARK: ColorPicker

    @Test func colorPickerShowsAWellBoundToTheSelection() throws {
        var chosen = Color.red
        let binding = Binding(get: { chosen }, set: { chosen = $0 })
        let hosted = Hosted(ColorPicker("Fill", selection: binding, supportsOpacity: false))
        #expect(hosted.frame(of: "Fill") != nil)
        let well = try #require(hosted.all(UIColorWell.self).first)
        #expect(!well.supportsAlpha)
        #expect(well.title == "Fill")
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        _ = well.selectedColor?.getRed(&r, green: &g, blue: &b, alpha: &a)
        #expect(r > 0.9 && g < 0.4)
        well.selectedColor = .blue
        well.sendActions(for: .valueChanged)
        #expect(chosen.uiColor.isEqual(UIColor.blue))
        // A CGColor selection works too.
        var cg = UIColor.green.cgColor
        let cgPicker = Hosted(ColorPicker(selection: Binding(get: { cg }, set: { cg = $0 })) { Text("Tint") })
        let cgWell = try #require(cgPicker.all(UIColorWell.self).first)
        #expect(cgWell.supportsAlpha)
        cgWell.selectedColor = .red
        cgWell.sendActions(for: .valueChanged)
        #expect(cg.components == UIColor.red.cgColor.components)
    }

    // MARK: Accessibility

    @Test func accessibilityActionsComeFromButtons() throws {
        var ran: [String] = []
        let show = true
        let hosted = Hosted(Text("Photo")
            .accessibilityLabel("Photo")
            .accessibilityActions {
                Button("Share") { ran.append("share") }
                if show {
                    Button { ran.append("delete") } label: { Label("Delete", systemImage: "trash") }
                }
                Text("Not an action")
            })
        let element = try #require(hosted.all(_AccessibilityView.self).first)
        let actions = try #require(element.accessibilityCustomActions)
        #expect(actions.map(\.name) == ["Share", "Delete"])
        for action in actions { _ = action.actionHandler?(action) }
        #expect(ran == ["share", "delete"])
    }

    @Test func accessibilityLabelFromAView() throws {
        struct Check: ToggleStyle {
            func makeBody(configuration: Configuration) -> some View {
                Image(systemName: "checkmark").accessibilityLabel { _ in configuration.label }
            }
        }
        let hosted = Hosted(Toggle("Remember me", isOn: .constant(true)).toggleStyle(Check()))
        let element = try #require(hosted.all(_AccessibilityView.self).first)
        #expect(element.accessibilityLabel == "Remember me")
    }

    @Test func labelsVisibilityHidesControlLabels() {
        var environment = EnvironmentValues()
        #expect(environment.labelsVisibility == .automatic)
        environment.labelsVisibility = .hidden
        #expect(environment.labelsHidden && environment.labelsVisibility == .hidden)
        let picker = Picker("Size", selection: .constant(1)) { Text("Small").tag(0); Text("Medium").tag(1) }
        #expect(Hosted(picker.labelsVisibility(.visible)).texts.contains("Size"))
        #expect(!Hosted(picker.labelsVisibility(.hidden)).texts.contains("Size"))
    }

    @Test func scopedAnimationAppliesTheBodysModifiers() {
        let hosted = Hosted(Text("Badge").animation(.default) { content in
            VStack { content; Text("Inside") }
        })
        #expect(hosted.texts.contains("Badge") && hosted.texts.contains("Inside"))
    }

    @Test func inlinePresentationIntentStylesText() throws {
        var message = AttributedString("Saved 100 files")
        let range = try #require(message.range(of: "100"))
        message[range].inlinePresentationIntent = [.stronglyEmphasized, .emphasized]
        let hosted = Hosted(Text(message))
        let text = try #require(hosted.label("Saved 100 files")?.attributedText)
        let font = try #require(text.attribute(.font, at: 6, effectiveRange: nil) as? UIFont)
        let plain = try #require(text.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)
        #expect(font.fontDescriptor.symbolicTraits.contains(.traitBold) && font.fontDescriptor.symbolicTraits.contains(.traitItalic))
        #expect(!plain.fontDescriptor.symbolicTraits.contains(.traitBold))
    }

    @Test func deprecatedAccessibilityModifiersStillApply() throws {
        let hosted = Hosted(Text("Bell")
            .accessibility(label: Text("Notifications"))
            .accessibility(hint: Text("Opens settings"))
            .accessibility(value: Text("On"))
            .accessibility(identifier: "bell")
            .accessibility(addTraits: .isButton))
        let element = try #require(hosted.all(_AccessibilityView.self).first)
        #expect(element.accessibilityLabel == "Notifications")
        #expect(element.accessibilityHint == "Opens settings")
        #expect(element.accessibilityValue == "On")
        #expect(element.accessibilityIdentifier == "bell")
        #expect(element.accessibilityTraits.contains(.button))
        let hidden = Hosted(Text("Decoration").accessibility(hidden: true))
        #expect(try #require(hidden.all(_AccessibilityView.self).first).accessibilityElementsHidden)
    }

    @Test func accessibilityCustomContentIsReadWithTheValueOrHint() throws {
        let subtitle = AccessibilityCustomContentKey(Text("Subtitle"), id: "subtitle")
        let hosted = Hosted(Text("Video")
            .accessibilityCustomContent(subtitle, Text("A sunset"))
            .accessibilityCustomContent("Length", "2 minutes", importance: .high)
            .accessibilityCustomContent(AccessibilityCustomContentKey("Removed"), nil))
        let element = try #require(hosted.all(_AccessibilityView.self).first)
        #expect(element.isAccessibilityElement)
        #expect(element.accessibilityHint == "Subtitle: A sunset")
        #expect(element.accessibilityValue == "Length: 2 minutes")
        #expect(subtitle == AccessibilityCustomContentKey(Text("Other"), id: "subtitle"))
        let content = AXCustomContent(label: "Rating", value: "4")
        content.importance = .high
        #expect((content.copy() as? AXCustomContent) == content)
    }

    // MARK: Environment and effects

    @Test func colorSchemeSetsTheEnvironment() {
        var seen: ColorScheme?
        _ = Hosted(EnvironmentProbe { seen = $0.colorScheme }.colorScheme(.dark))
        #expect(seen == .dark)
    }

    @Test func flipsForRightToLeftMirrorsOnlyInRightToLeft() {
        let rtl = Hosted(Color.red.frame(width: 20, height: 10)
            .flipsForRightToLeftLayoutDirection(true)
            .environment(\.layoutDirection, .rightToLeft))
        let flipped = rtl.all(_SwiftUIContainerView.self).contains { $0.transform.a == -1 }
        #expect(flipped)
        let ltr = Hosted(Color.red.frame(width: 20, height: 10).flipsForRightToLeftLayoutDirection(true))
        #expect(!ltr.all(_SwiftUIContainerView.self).contains { $0.transform.a == -1 })
        let off = Hosted(Color.red.frame(width: 20, height: 10)
            .flipsForRightToLeftLayoutDirection(false)
            .environment(\.layoutDirection, .rightToLeft))
        #expect(!off.all(_SwiftUIContainerView.self).contains { $0.transform.a == -1 })
    }

    @Test func colorMixInterpolates() {
        func rgb(_ color: Color) -> (CGFloat, CGFloat, CGFloat) {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            _ = color.uiColor.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light)).getRed(&r, green: &g, blue: &b, alpha: &a)
            return (r, g, b)
        }
        let black = Color(red: 0, green: 0, blue: 0), white = Color(red: 1, green: 1, blue: 1)
        let device = rgb(black.mix(with: white, by: 0.5, in: .device))
        #expect(abs(device.0 - 0.5) < 0.01 && abs(device.2 - 0.5) < 0.01)
        // Halfway in Oklab is lighter than halfway in sRGB components for black to white.
        let perceptual = rgb(black.mix(with: white, by: 0.5))
        #expect(perceptual.0 > 0.35 && perceptual.0 < 0.45)
        #expect(abs(perceptual.0 - perceptual.1) < 0.01)
        let end = rgb(Color(red: 1, green: 0, blue: 0).mix(with: Color(red: 0, green: 0, blue: 1), by: 2))
        #expect(end.0 < 0.01 && end.2 > 0.99)
    }

    // MARK: Layout

    @Test func safeAreaBarSitsAlongTheEdge() throws {
        let hosted = Hosted(Color.red.safeAreaBar(edge: .bottom, spacing: 0) { Color.blue.frame(height: 40) },
                            size: CGSize(width: 200, height: 400))
        let frames = hosted.shapeFrames().sorted { $0.minY < $1.minY }
        try #require(frames.count == 2)
        let (content, bar) = (frames[0], frames[1])
        // The bar is at the bottom of the safe area, and the content fills the rest above it.
        #expect(abs(bar.maxY - (400 - hosted.view.safeAreaInsets.bottom)) < 1)
        #expect(bar.height == 40)
        #expect(abs(content.maxY - bar.minY) < 1)
    }

    @Test func defaultScrollAnchorStartsAtTheBottomAndKeepsIt() async throws {
        let rows = RowCount()
        let hosted = Hosted(GrowingList(rows: rows).defaultScrollAnchor(.bottom), size: CGSize(width: 200, height: 400))
        let scroll = try #require(hosted.all(_ScrollHostView.self).first)
        #expect(abs(scroll.contentOffset.y - (2000 - 400)) < 1)
        // More rows: the end stays in view.
        rows.count = 50
        await hosted.settle()
        #expect(abs(scroll.contentOffset.y - (2500 - 400)) < 1)
        // Only for size changes: it starts at the top, and keeps the bottom when the content grows.
        let other = RowCount()
        let top = Hosted(GrowingList(rows: other).defaultScrollAnchor(.bottom, for: .sizeChanges), size: CGSize(width: 200, height: 400))
        let topScroll = try #require(top.all(_ScrollHostView.self).first)
        #expect(topScroll.contentOffset.y == 0)
        other.count = 41
        await top.settle()
        #expect(abs(topScroll.contentOffset.y - 50) < 1)
    }

    @Test func defaultScrollAnchorAlignsSmallContent() throws {
        let hosted = Hosted(ScrollView { Text("Only").frame(height: 50) }.defaultScrollAnchor(.top, for: .alignment),
                            size: CGSize(width: 200, height: 400))
        let only = try #require(hosted.frame(of: "Only"))
        #expect(only.minY < 20)
    }

    @Test func labelSpacingAndReservedIconWidth() throws {
        let hosted = Hosted(Label { Text("Title") } icon: { Color.red.frame(width: 10, height: 10) }
            .labelIconToTitleSpacing(20)
            .labelReservedIconWidth(30))
        let title = try #require(hosted.frame(of: "Title"))
        let icon = try #require(hosted.shapeFrames().first)
        // The icon is centered in 30 points, then 20 points to the title.
        #expect(abs(title.minX - (icon.midX + 15 + 20)) < 1)
    }

    @Test func reservedRegionsAreEmptyOnAndroid() {
        var regions: [ReservedRegion]?
        _ = Hosted(GeometryReader { proxy in
            Color.clear.onAppear { regions = proxy.reservedRegions(kind: .division) }
        })
        #expect(regions == [])
        #expect(EdgeInsets(NSDirectionalEdgeInsets(EdgeInsets(top: 1, leading: 2, bottom: 3, trailing: 4)))
            == EdgeInsets(top: 1, leading: 2, bottom: 3, trailing: 4))
    }

    // MARK: Shapes, Canvas and gestures

    @Test func animatableMacroMakesAnimatableData() {
        var wedge = Wedge(angle: 1, inset: 2)
        #expect(wedge.animatableData.first == 1 && wedge.animatableData.second == 2)
        wedge.animatableData = AnimatablePair(3, 4)
        #expect(wedge.angle == 3 && wedge.inset == 4 && wedge.label == "wedge")
        var pulse = Pulse(radius: 5)
        pulse.animatableData = 6
        #expect(pulse.radius == 6)
        func isAnimatable<T: Animatable>(_ value: T) -> Bool { true }
        #expect(isAnimatable(pulse))
        var disc = AnimatablePublicDisc(scale: 1)
        disc.animatableData = 2
        var counter = AnimatableCounter(value: 1)
        counter.animatableData = 3
        var shake = AnimatableShake(amount: 1)
        shake.animatableData = 4
        #expect(disc.scale == 2 && counter.value == 3 && shake.amount == 4)
    }

    @Test func canvasFillsWithARadialGradient() throws {
        Platforms.current = HeadlessPlatform()
        let renderer = ImageRenderer(content: Canvas { context, size in
            let gradient = Gradient(colors: [Color(red: 1, green: 0, blue: 0), Color(red: 0, green: 0, blue: 1)])
            context.fill(Path(CGRect(origin: .zero, size: size)),
                         with: .radialGradient(gradient, center: CGPoint(x: 20, y: 20), startRadius: 0, endRadius: 20))
        }.frame(width: 40, height: 40))
        let image = try #require(renderer.cgImage)
        let center = pixel(image, 20, 20), edge = pixel(image, 1, 20)
        #expect(center[0] > 200 && center[2] < 60)
        #expect(edge[2] > 200 && edge[0] < 60)
    }

    @Test func canvasTextKeepsItsOwnColor() throws {
        Platforms.current = HeadlessPlatform()
        let renderer = ImageRenderer(content: Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
            // The text's own color wins over the context's foreground shading.
            context.draw(Text("IIIIIIII").font(.system(size: 40)).bold().foregroundColor(Color(red: 1, green: 1, blue: 1)),
                         at: CGPoint(x: size.width / 2, y: size.height / 2))
        }.frame(width: 200, height: 60))
        let image = try #require(renderer.cgImage)
        var brightest = 0
        for x in 0..<image.width { brightest = max(brightest, Int(pixel(image, x, image.height / 2)[0])) }
        #expect(brightest > 200)
    }

    @Test func spatialTapAndMagnifyGesturesMakeRecognizers() {
        let tap = SpatialTapGesture(count: 2).onEnded { _ in }
        let tapRecognizer = tap.makeRecognizer() as? UITapGestureRecognizer
        #expect(tapRecognizer?.numberOfTapsRequired == 2)
        let magnify = MagnifyGesture().onChanged { _ in }
        #expect(magnify.makeRecognizer() is UIPinchGestureRecognizer)
        let hosted = Hosted(Color.red.frame(width: 50, height: 50).gesture(SpatialTapGesture().onEnded { _ in }))
        #expect(hosted.all(UIView.self).contains { $0.gestureRecognizers?.contains { $0 is UITapGestureRecognizer } == true })
    }

    @Test func presentationSizingAndToolbarBackgroundCompile() {
        let hosted = Hosted(Text("Sheet").presentationSizing(.fitted).presentationSizing(.form.fitted(horizontal: false, vertical: true)))
        #expect(hosted.frame(of: "Sheet") != nil)
        let root = PresentationSizingRoot { _ in CGSize(width: 10, height: 20) }
        let proposal = FittedPresentationSizing().proposedSize(for: root, context: PresentationSizingContext())
        #expect(proposal == ProposedViewSize(width: 10, height: 20))
        let toolbar = Hosted(NavigationStack {
            Text("Body").toolbar { ToolbarItem { Text("Item") }.sharedBackgroundVisibility(.hidden) }
        })
        #expect(toolbar.frame(of: "Body") != nil)
    }
}
}

/// Calls `read` with the environment it's given.
private struct EnvironmentProbe: View {
    let read: (EnvironmentValues) -> Void
    @Environment(\.self) private var environment
    var body: some View {
        read(environment)
        return Color.clear
    }
}

@MainActor private final class RowCount: ObservableObject {
    @Published var count = 40
}

/// A scroll view of 50-point rows, as many as `rows` says.
private struct GrowingList: View {
    @ObservedObject var rows: RowCount
    var body: some View {
        ScrollView {
            VStack(spacing: 0) { ForEach(0..<rows.count, id: \.self) { i in Text("Row \(i)").frame(height: 50) } }
        }
    }
}

extension SwiftUISharedStateTests {
    /// Markdown in `Text`, springs, row insets by edge, and the iOS 17 to 26 initializers and modifiers apps use.
    @MainActor @Suite struct NewerAPIsTests {
        @Test func markdownIntentsAndBackgroundColorStyleTheRuns() throws {
            var markdown = try AttributedString(markdown: "plain **bold** *italic* ~~gone~~")
            if let range = markdown.range(of: "plain") { markdown[range].backgroundColor = Color.red }
            let drawn = Text.convert(markdown, style: TextStyle(font: .body, color: .black), environment: EnvironmentValues())
            func attributes(of word: String) -> [NSAttributedString.Key: Any] {
                drawn.attributes(at: (drawn.string as NSString).range(of: word).location, effectiveRange: nil)
            }
            let plain = try #require(attributes(of: "plain")[.font] as? UIFont)
            let bold = try #require(attributes(of: "bold")[.font] as? UIFont)
            let italic = try #require(attributes(of: "italic")[.font] as? UIFont)
            #expect(bold.fontDescriptor.symbolicTraits.contains(.traitBold))
            #expect(!plain.fontDescriptor.symbolicTraits.contains(.traitBold))
            #expect(italic.fontDescriptor.symbolicTraits.contains(.traitItalic))
            #expect(attributes(of: "gone")[.strikethroughStyle] != nil)
            #expect(attributes(of: "plain")[.backgroundColor] != nil)
            #expect(attributes(of: "bold")[.backgroundColor] == nil)
        }

        @Test func springsFollowTheirClosedFormMotion() {
            let spring = Spring(mass: 1, stiffness: 606.5, damping: 21.4)
            #expect(abs(spring.dampingRatio - 21.4 / (2 * 606.5.squareRoot())) < 1e-9)
            #expect(spring.value(fromValue: 10.0, toValue: 0, initialVelocity: 0, time: 0) == 10)
            #expect(abs(spring.velocity(fromValue: 0.0, toValue: 0, initialVelocity: 5, time: 0) - 5) < 1e-9)
            // An underdamped spring overshoots, then settles at its target.
            let samples = stride(from: 0.0, through: 1, by: 0.01).map {
                spring.value(fromValue: 10.0, toValue: 0, initialVelocity: 0, time: $0)
            }
            #expect(samples.contains { $0 < 0 })
            #expect(abs(spring.value(fromValue: 10.0, toValue: 0, initialVelocity: 0, time: 5)) < 1e-6)
            // The velocity is the value's rate of change.
            let t = 0.1, h = 1e-6
            let slope = (spring.value(fromValue: 10.0, toValue: 0, initialVelocity: 3, time: t + h)
                - spring.value(fromValue: 10.0, toValue: 0, initialVelocity: 3, time: t - h)) / (2 * h)
            #expect(abs(slope - spring.velocity(fromValue: 10.0, toValue: 0, initialVelocity: 3, time: t)) < 1e-4)
            // Critically damped and overdamped springs don't overshoot.
            for ratio in [1.0, 2.0] {
                let s = Spring(response: 0.5, dampingRatio: ratio)
                #expect(abs(s.dampingRatio - ratio) < 1e-9)
                #expect(stride(from: 0.0, through: 3, by: 0.05).allSatisfy { s.value(target: 1.0, time: $0) <= 1 + 1e-9 })
            }
            #expect(abs(Spring(duration: 0.5, bounce: 0.3).bounce - 0.3) < 1e-9)
        }

        @Test func rowInsetsByEdgeKeepTheOtherEdges() {
            let defaults = EdgeInsets(top: 11, leading: 16, bottom: 11, trailing: 16)
            var edges = _ListRowEdgeInsets()
            edges.top = .some(0)
            edges.leading = .some(nil)
            let insets = edges.applied(to: EdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4), defaults: defaults)
            #expect(insets == EdgeInsets(top: 0, leading: 16, bottom: 4, trailing: 4))

            let hosted = Hosted(List {
                Text("Inset").listRowInsets(.vertical, 0).listRowInsets(.leading, 60)
                Text("Default")
            }.listStyle(.plain), size: CGSize(width: 320, height: 600))
            let inset = hosted.frame(of: "Inset"), plain = hosted.frame(of: "Default")
            #expect((inset?.minX ?? 0) >= 60)
            #expect((plain?.minX ?? 100) < 60)
        }

        @Test func newerInitializersAndModifiersBuildTheirViews() {
            struct Sample: View {
                @State var text = ""
                var body: some View {
                    VStack {
                        TimelineView(.animation(paused: true)) { context in
                            let seconds = context.date.timeIntervalSinceReferenceDate
                            Text("Tick").rotationEffect(.degrees(seconds.truncatingRemainder(dividingBy: 1)))
                        }
                        Text("Fade").animation(.easeOut) { $0.opacity(0.5) }
                        Button(role: .cancel) {}
                        TextField(text: $text, prompt: Text("Prompt"), axis: .vertical) { Text("Field") }
                        RadialGradient(stops: [.init(color: .red, location: 0), .init(color: .blue, location: 1)],
                                       center: .center, startRadius: 0, endRadius: 10)
                    }
                }
            }
            let hosted = Hosted(Sample())
            #expect(hosted.frame(of: "Tick") != nil)
            #expect(hosted.frame(of: "Fade") != nil)
            #expect(hosted.frame(of: "Cancel") != nil)
        }
    }
}
