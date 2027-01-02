import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

extension SwiftUISharedStateTests {
@MainActor @Suite struct ErasedShapeStyleJourneyTests {
    @Test func runtimeShapeAndStyleChoicesKeepFillAndInnerStrokeSeparate() throws {
        let outlines: [any InsettableShape] = [Circle(), RoundedRectangle(cornerRadius: 4)]
        let styles: [any ShapeStyle] = [Color.red, Color.blue]
        for (shape, style) in zip(outlines, styles) {
            let fill: any View = shape.fill(style, style: FillStyle())
            let thin: any View = shape.strokeBorder(style, lineWidth: 2, antialiased: false)
            let heavy: any View = shape.strokeBorder(style, style: StrokeStyle(lineWidth: 6), antialiased: true)
            let hosted = Hosted(HStack {
                AnyView(erasing: fill).frame(width: 40, height: 40)
                AnyView(erasing: thin).frame(width: 40, height: 40)
                AnyView(erasing: heavy).frame(width: 40, height: 40)
            })
            let layers = hosted.all(_ShapeHostView.self).map(\.shapeLayer)
            try #require(layers.count == 3)
            let color = style._resolve(in: EnvironmentValues()).color.cgColor
            #expect(layers[0].fillColor == color && layers[0].strokeColor == nil)
            #expect(layers[1].strokeColor == color && layers[1].lineWidth == 2)
            #expect(layers[2].strokeColor == color && layers[2].lineWidth == 6)
        }
    }
}
}
