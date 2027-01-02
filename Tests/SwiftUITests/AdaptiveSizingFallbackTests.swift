import CoreGraphics
import Foundation
import QuartzCore
import Testing
import UIKitPlatform
@testable import SwiftUI
@testable import UIKit

private struct PreferredPane: UIViewControllerRepresentable {
    let size: CGSize

    func makeUIViewController(context: Context) -> UIViewController {
        let controller = UIViewController()
        controller.view = UIView()
        return controller
    }

    func updateUIViewController(_ controller: UIViewController, context: Context) {
        controller.preferredContentSize = size
    }
}

private struct ShipmentReference: ReferenceConvertible {
    typealias ReferenceType = NSString
    let number: String
    var description: String { number }
    var debugDescription: String { number }

    func _bridgeToObjectiveC() -> NSString { number as NSString }
    static func _forceBridgeFromObjectiveC(_ source: NSString, result: inout ShipmentReference?) {
        result = ShipmentReference(number: source as String)
    }
    static func _conditionallyBridgeFromObjectiveC(_ source: NSString, result: inout ShipmentReference?) -> Bool {
        result = ShipmentReference(number: source as String)
        return true
    }
    static func _unconditionallyBridgeFromObjectiveC(_ source: NSString?) -> ShipmentReference {
        ShipmentReference(number: source.map { $0 as String } ?? "")
    }
}

private final class RejectingReferenceFormatter: Formatter, @unchecked Sendable {
    override func string(for obj: Any?) -> String? { nil }
}

extension SwiftUISharedStateTests {
    @MainActor @Suite struct AdaptiveSizingFallbackTests {
        private func measure<V: View>(_ content: V, _ proposal: ProposedViewSize = .unspecified) throws -> CGSize {
            let host = Hosted(content)
            let view = try #require(host.view as? _UIHostingView<V>)
            return view.host.sizeThatFits(proposal)
        }

        @Test func preferredControllerDimensionsOverrideOnlyTheSpecifiedAxis() throws {
            let flexibleHeight = PreferredPane(size: CGSize(width: 48, height: 0))
            let flexibleWidth = PreferredPane(size: CGSize(width: 0, height: 36))
            let proposal = ProposedViewSize(width: 130, height: 70)
            let narrow = try measure(flexibleHeight)
            let short = try measure(flexibleWidth)
            let taller = try measure(flexibleHeight, proposal)
            let wider = try measure(flexibleWidth, proposal)
            #expect(narrow == CGSize(width: 48, height: 10))
            #expect(short == CGSize(width: 10, height: 36))
            #expect(taller == CGSize(width: 48, height: 70))
            #expect(wider == CGSize(width: 130, height: 36))
        }

        @Test func controlsChooseAnIdealWidthBeforeLayoutAndFollowAFiniteProposal() throws {
            let progress = _ProgressBar(fraction: 0.4)
            let slider = _SliderRepresentable(value: .constant(3), bounds: 0...5, step: 1, onEditingChanged: { _ in })
            let search = _InlineSearchBar(node: nil)
            let unconstrainedBar = try measure(progress)
            let unconstrainedSlider = try measure(slider)
            let unconstrainedSearch = try measure(search)
            #expect(unconstrainedBar == CGSize(width: 100, height: 4))
            #expect(unconstrainedSlider.width == 200 && unconstrainedSlider.height >= 31)
            #expect(unconstrainedSearch.width == 320 && unconstrainedSearch.height > 0)
            let proposal = ProposedViewSize(width: 180, height: nil)
            let bar = try measure(progress, proposal)
            let track = try measure(slider, proposal)
            let field = try measure(search, proposal)
            #expect(bar == CGSize(width: 180, height: 4))
            #expect(track.width == 180 && track.height == unconstrainedSlider.height)
            #expect(field.width == 180 && field.height > 0)
        }

        @Test func implicitMinimumSpacingWorksInsideAndOutsideAStack() throws {
            let flexible = try measure(Spacer())
            let explicit = try measure(Spacer(minLength: 12), ProposedViewSize(width: nil, height: 40))
            let stack = try measure(HStack(spacing: 0) {
                Color.red.frame(width: 24, height: 16)
                Spacer()
                Color.blue.frame(width: 28, height: 20)
            })
            #expect(flexible == CGSize(width: 8, height: 8))
            #expect(explicit == CGSize(width: 12, height: 40))
            #expect(stack == CGSize(width: 60, height: 20))
            let horizontal = try measure(Divider())
            let vertical = try measure(HStack(spacing: 0) { Divider() })
            #expect(horizontal.width == 10 && horizontal.height > 0)
            #expect(vertical.width == horizontal.height && vertical.height == 10)
        }

        @Test func firstFittingContentChecksOnlyTheDimensionsThatHaveLimits() throws {
            let candidates = ViewThatFits {
                Text("Long").frame(width: 180, height: 48)
                Text("Narrow").frame(width: 72, height: 48)
                Text("Short").frame(width: 60, height: 20)
            }
            let ideal = try measure(candidates)
            let narrow = try measure(candidates, ProposedViewSize(width: 100, height: nil))
            let compact = try measure(candidates, ProposedViewSize(width: nil, height: 24))
            #expect(ideal == CGSize(width: 180, height: 48))
            #expect(narrow == CGSize(width: 72, height: 48))
            #expect(compact == CGSize(width: 60, height: 20))
            let host = Hosted(candidates, size: CGSize(width: 100, height: 60))
            #expect(host.texts == ["Narrow"])
            let empty = try measure(ViewThatFits { EmptyView() })
            #expect(empty == .zero)
        }

        @Test func insetHeadersAndSidebarsTouchTheContentWithoutExtraSpacing() throws {
            let banner = Hosted(Color.blue.safeAreaInset(edge: .top) {
                Color.red.frame(height: 18)
            }, size: CGSize(width: 100, height: 80))
            let column = banner.shapeFrames().sorted { $0.minY < $1.minY }
            try #require(column.count == 2)
            #expect(column[0].height == 18)
            #expect(column[0].maxY == column[1].minY)
            let sidebar = Hosted(Color.blue.safeAreaInset(edge: .trailing) {
                Color.red.frame(width: 22)
            }, size: CGSize(width: 100, height: 80))
            let row = sidebar.shapeFrames().sorted { $0.minX < $1.minX }
            try #require(row.count == 2)
            #expect(row[1].width == 22)
            #expect(row[0].maxX == row[1].minX)
        }

        @Test func inlineReferencesRetainTheirDescriptionWhenAFormatterRejectsThem() throws {
            let reference = ShipmentReference(number: "BOX-12")
            let formatter = RejectingReferenceFormatter()
            let key: LocalizedStringKey = "Item \(reference, formatter: formatter)"
            let caption = Text(key) + Text(verbatim: " / ") + Text("Pending")
            let standalone = Text(reference, formatter: formatter)
            #expect(standalone.plainString(in: EnvironmentValues()).isEmpty)
            #expect(caption.plainString(in: EnvironmentValues()) == "Item BOX-12 / Pending")
            #expect(Hosted(caption).texts == ["Item BOX-12 / Pending"])
            var invoked = 0
            let icon = Button(role: .destructive, action: { invoked += 1 }) { Color.red }
            let button = try #require(ViewInspection.buttons(in: icon).first)
            #expect(button.title.isEmpty && button.role == .destructive)
            button.action()
            #expect(invoked == 1)
        }
    }
}

private struct CutCornerMask: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: rect.origin)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

extension SwiftUISharedStateTests {
    @MainActor @Suite struct HostedViewFallbackTests {
        @Test func aNonrectangularClipUsesTheFullViewBoundsAndTracksSizeChanges() throws {
            func tile(width: CGFloat) -> some View {
                Color.red.frame(width: width, height: 32)
                    .clipShape(CutCornerMask(), style: FillStyle(eoFill: true))
            }
            let host = Hosted(tile(width: 96))
            for width: CGFloat in [96, 48] {
                host.controller.rootView = tile(width: width)
                host.layout()
                let layers = host.all(_SwiftUIContainerView.self).compactMap { $0.layer.mask as? CAShapeLayer }
                let mask = try #require(layers.first)
                let expected = CGRect(x: 0, y: 0, width: width, height: 32)
                #expect(mask.frame == expected)
                #expect(mask.cornerRadius == 0)
                #expect(mask.fillRule == .evenOdd)
                #expect(mask.path?.boundingBox == expected)
            }
        }

        @Test func geometryIsAvailableBeforeAttachingToAWindowAndFollowsResizing() throws {
            Platforms.current = HeadlessPlatform()
            var reported: [CGRect] = []
            let reader = GeometryReader { proxy in
                Text(verbatim: "Width \(Int(proxy.size.width))")
            }.onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }, action: { frame in
                reported.append(frame)
            })
            let view = _UIHostingView(rootView: reader)
            #expect(view.window == nil)
            for width: CGFloat in [120, 200] {
                let bounds = CGRect(x: 0, y: 0, width: width, height: 50)
                view.frame = bounds
                view.setNeedsLayout()
                view.layoutIfNeeded()
                #expect(reported.last == bounds)
                let count = reported.count
                view.setNeedsLayout()
                view.layoutIfNeeded()
                #expect(reported.count == count)
            }
            view.host.tearDown()
        }

        @Test func missingTextFieldPromptsUseTheLabelAndPreserveAnExplicitOverride() throws {
            let resource: LocalizedStringResource = "Postal code"
            let label = String("Town")
            let host = Hosted(VStack {
                TextField(resource, text: .constant(""), prompt: nil)
                TextField(label, text: .constant(""), prompt: nil)
                TextField(label, text: .constant(""), prompt: Text("City or town"))
            })
            let fields = host.all(UITextField.self)
            #expect(fields.compactMap(\.placeholder) == ["Postal code", "Town", "City or town"])
            let editor = _TextFieldRepresentable(text: .constant(""), placeholder: "Town", isSecure: false,
                                                  environment: EnvironmentValues(), focus: nil,
                                                  onEditingChanged: { _ in }, onCommit: {})
            let field = Hosted(editor)
            let node = try #require((field.view as? _UIHostingView<_TextFieldRepresentable>)?.host.root)
            let ideal = node.sizeThatFits(.unspecified)
            #expect(ideal.width >= 100 && ideal.height >= 22)
            #expect(node.sizeThatFits(ProposedViewSize(width: 70, height: nil)).width == 70)
        }

        @Test func timersForAFinishedIntervalClampToTheEndWithoutAPauseTime() {
            let start = Date(timeIntervalSince1970: 100)
            let interval = start...start.addingTimeInterval(125)
            let elapsed: LocalizedStringKey = "Elapsed \(timerInterval: interval, countsDown: false, showsHours: false)"
            let host = Hosted(VStack {
                Text(elapsed)
                Text(timerInterval: interval, countsDown: true, showsHours: false)
                Text(timerInterval: interval, countsDown: false, showsHours: true)
            })
            #expect(host.texts == ["Elapsed 2:05", "0:00", "0:02:05"])
        }

        @Test func editAndSearchLabelsWorkWithoutAContainerBindingOrSearchTerm() async {
            let host = Hosted(VStack {
                EditButton()
                SearchUnavailableContent.Label(text: nil)
                SearchUnavailableContent.Label(text: "Dates")
            })
            #expect(host.texts.contains("No Results"))
            #expect(host.texts.contains("No Results for “Dates”"))
            #expect(host.texts.contains("Edit"))
            await host.tap(text: "Edit")
            #expect(host.texts.contains("Edit"))
            #expect(!host.texts.contains("Done"))
        }

        @Test func missingImagesAndEmptySymbolsDoNotReserveSpaceOnTheCanvas() throws {
            Platforms.current = HeadlessPlatform()
            let canvas = try #require(CGContext(data: nil, width: 16, height: 16, bitsPerComponent: 8,
                                                bytesPerRow: 64, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: 0))
            let context = GraphicsContext(cgContext: canvas, environment: EnvironmentValues(),
                                          symbols: ["empty": EmptyView()])
            let absent = context.resolve(Image("absent-inventory-icon-46d8"))
            #expect(absent.cgImage == nil && absent.baseline == 0 && absent.size == .zero)
            #expect(context.resolveSymbol(id: "missing") == nil)
            let empty = try #require(context.resolveSymbol(id: "empty"))
            #expect(empty.size == .zero && empty.image == nil)
            #expect(context.resolveSymbol(id: "empty")?.size == .zero)
        }

        @Test func unweightedFontsResolveToTheRegularWeight() {
            Platforms.current = HeadlessPlatform()
            let normal = Font.system(size: 19).resolve(in: Font.Context(dynamicTypeSize: .large, legibilityWeight: nil))
            #expect(normal.weight == .regular && !normal.isBold)
            #expect(normal.pointSize == 19)
        }
    }
}
