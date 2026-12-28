// lint-allow: description: checks the static type of the modified view.
// Swift 6 checks that the modifiers which only build a view value can be called outside the main actor, as on
// iOS, where SwiftUI declares them `nonisolated`. This target is in the Swift 6 language mode on purpose: in the
// Swift 5 mode the isolation errors these guard against aren't reported.
import SwiftUI
import Testing

extension Shape {
    // A nonisolated helper in the shape of ones apps write: fill and outline a shape at once.
    func filledAndOutlined(fill: Color, outline: Color, width: CGFloat) -> some View {
        stroke(outline, lineWidth: width).background(self.fill(fill))
    }
}

extension View {
    nonisolated func decorated() -> some View {
        self
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.red)
            .overlay(Rectangle().stroke(Color.blue, lineWidth: 1))
            .background(alignment: .center) { Color.green }
            .overlay(alignment: .top) { EmptyView() }
            .opacity(0.5)
            .cornerRadius(4)
            .clipShape(Capsule())
            .font(.body)
            .foregroundColor(.white)
            .environment(\.lineLimit, 2)
            .modifier(EmptyModifier())
    }
}

private enum Tag: LayoutValueKey { static let defaultValue = 0 }

extension View {
    // The layout modifiers, one from each group AndroidKit declares them in.
    nonisolated func arranged() -> some View {
        self
            .fixedSize()
            .layoutPriority(1)
            .offset(x: 2, y: 2)
            .aspectRatio(1, contentMode: .fit)
            .alignmentGuide(.leading) { $0.width }
            .layoutValue(key: Tag.self, value: 1)
            .position(x: 10, y: 10)
            .containerRelativeFrame(.horizontal)
            .hidden()
            .flipsForRightToLeftLayoutDirection(true)
    }

    nonisolated func modifiedTwice() -> some View {
        modifier(EmptyModifier.identity.concat(EmptyModifier()))
    }
}

/// Default values of stored properties are made outside any actor, so the initializers they call must be
/// nonisolated: calls the compiler lets through in a nonisolated function (SwiftUI's types are `@preconcurrency`) are
/// errors here.
struct Placeholders {
    var view = EmptyView()
    var modifier = EmptyModifier()
    var identity = EmptyModifier.identity
    var composed = EmptyModifier().concat(EmptyModifier.identity)
}

@Suite struct NonisolatedModifierTests {
    @Test nonisolated func shapeModifiersOffTheMainActor() {
        let view = Circle().filledAndOutlined(fill: .red, outline: .blue, width: 2)
        #expect(String(describing: type(of: view)).contains("ModifiedContent"))
    }

    @Test nonisolated func viewModifiersOffTheMainActor() async {
        let typeName = await Task.detached { String(describing: type(of: Rectangle().decorated())) }.value
        #expect(typeName.contains("ModifiedContent"))
    }

    @Test nonisolated func layoutAndCompositionModifiersOffTheMainActor() async {
        let typeName = await Task.detached { String(describing: type(of: Rectangle().arranged().modifiedTwice())) }.value
        #expect(typeName.contains("ModifiedContent"))
        #expect(String(describing: type(of: Placeholders().composed)).contains("ModifiedContent"))
    }
}
