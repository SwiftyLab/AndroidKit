import Foundation
import Testing
import UIKitPlatform
@testable import SwiftUI
@testable import UIKit

/// Records a geometry proxy's frame in a named space, for the stretchy-header tests.
@MainActor final class MinYRecorder {
    var values: [CGFloat] = []
}

extension SwiftUISharedStateTests {
/// Geometry readers in named spaces under a safe area, and resizable images sized by their aspect ratio, laid out
/// as iOS lays them out.
@MainActor @Suite struct ImageAndGeometryParityTests {
    /// A screen with a status bar's worth of safe area at the top, while `body` runs.
    private func withSafeArea(_ body: () throws -> Void) rethrows {
        let saved = UIScreen.main._display
        defer { UIScreen.main._update(saved) }
        UIScreen.main._update(DisplayInfo(width: 400, height: 800, scale: 1, safeArea: SIMD4(47, 0, 34, 0)))
        try body()
    }

    private func platform() -> HeadlessPlatform { HeadlessPlatform(display: DisplayInfo(width: 400, height: 800, scale: 1)) }

    /// A header that stretches when pulled down: its height is 180 plus how far below the scroll view's top it is.
    private struct StretchyHeader: View {
        let space: String
        let recorder: MinYRecorder
        var body: some View {
            GeometryReader { proxy in
                let minY = proxy.frame(in: .named(space)).minY
                Color.red
                    .frame(width: proxy.size.width, height: 180 + max(0, minY))
                    .offset(y: -max(0, minY))
                    .onAppear { recorder.values.append(minY) }
                    .onChange(of: minY) { _, new in recorder.values.append(new) }
            }
            .frame(height: 180)
        }
    }

    private func redFrame(_ hosted: Hosted<some View>) throws -> CGRect {
        let frames = hosted.shapeFrames()
        return try #require(frames.min { $0.minY < $1.minY })
    }

    @Test func namedSpaceOfAScrollViewStartsAtItsContent() throws {
        try withSafeArea {
            let recorder = MinYRecorder()
            let hosted = Hosted(ScrollView {
                VStack(spacing: 0) {
                    StretchyHeader(space: "s", recorder: recorder)
                    Color.blue.frame(height: 1000)
                }
            }.coordinateSpace(name: "s"), platform: platform())
            hosted.layout()
            #expect(hosted.view.safeAreaInsets.top == 47)
            #expect(recorder.values.last == 0)
            let red = try redFrame(hosted)
            #expect(red.height == 180)
            #expect(red.minY == 47)
        }
    }

    /// A scroll view that ignores the top safe area shows its content from the top of the screen, under the
    /// status bar, as on iOS: it isn't inset by the safe area, so a header there is at rest at 0.
    @Test func scrollViewIgnoringTheTopSafeAreaIsntInset() throws {
        try withSafeArea {
            let recorder = MinYRecorder()
            let hosted = Hosted(ScrollView {
                VStack(spacing: 0) {
                    StretchyHeader(space: "s", recorder: recorder)
                    Color.blue.frame(height: 1000)
                }
            }.coordinateSpace(name: "s").ignoresSafeArea(edges: .top), platform: platform())
            hosted.layout()
            let scroll = try #require(hosted.all(_ScrollHostView.self).first)
            #expect(scroll.adjustedContentInset.top == 0)
            #expect(scroll.contentOffset.y == 0)
            #expect(recorder.values.last == 0)
            let red = try redFrame(hosted)
            #expect(red.minY == 0)
            #expect(red.height == 180)
        }
    }

    /// The same with a space no view names: iOS measures in the window's space then, and the header is at the
    /// top of the screen.
    @Test func unnamedSpaceIsTheWindowsUnderAScrollViewIgnoringTheSafeArea() throws {
        try withSafeArea {
            let recorder = MinYRecorder()
            let hosted = Hosted(ScrollView {
                VStack(spacing: 0) {
                    StretchyHeader(space: "nowhere", recorder: recorder)
                    Color.blue.frame(height: 1000)
                }
            }.ignoresSafeArea(edges: .top), platform: platform())
            hosted.layout()
            #expect(recorder.values.last == 0)
            let red = try redFrame(hosted)
            #expect(red.height == 180)
        }
    }

    // MARK: Resizable images

    private func image(width: Int, height: Int, scale: CGFloat = 1) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        return UIGraphicsImageRenderer(size: CGSize(width: CGFloat(width) / scale, height: CGFloat(height) / scale), format: format).image { context in
            UIColor.green.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
    }

    private func imageFrame(_ hosted: Hosted<some View>) throws -> CGRect {
        let view = try #require(hosted.all(_ImageView.self).first)
        return view.convert(view.bounds, to: hosted.window)
    }

    /// `resizable().scaledToFit()` in a frame as wide as it's offered fills the width, its height from the image's
    /// aspect ratio, as on iOS (350 x 175 for a 2:1 image at 350 wide).
    @Test func scaledToFitImageFillsAFlexibleFramesWidth() throws {
        let picture = image(width: 300, height: 150)
        let hosted = Hosted(ScrollView {
            VStack(alignment: .leading) {
                Text("Title")
                Image(uiImage: picture).resizable().scaledToFit()
                    .frame(maxWidth: .infinity, minHeight: 120, alignment: .center)
                    .clipped()
                Text("Below")
            }
            .frame(width: 350)
        }, platform: platform())
        let frame = try imageFrame(hosted)
        #expect(frame.size == CGSize(width: 350, height: 175))
        let below = try #require(hosted.frame(of: "Below"))
        #expect(below.minY >= frame.maxY)
    }

    /// The same in a card that's as tall as it can be (`maxHeight: .infinity`) inside a scroll view.
    @Test func scaledToFitImageInAnInfinitelyTallFrame() throws {
        let picture = image(width: 547, height: 282)
        let hosted = Hosted(ScrollView {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Title")
                    Image(uiImage: picture).resizable().scaledToFit()
                        .frame(maxWidth: .infinity, minHeight: 120, alignment: .center)
                        .clipped()
                    Text("Below")
                }
                .padding(16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .clipped()
            }
            .padding(.horizontal, 25)
        }, platform: platform())
        let frame = try imageFrame(hosted)
        #expect(abs(frame.width - 318) < 0.5)
        #expect(abs(frame.height - 318 * 282 / 547) < 0.5)
    }
    /// A card as tall as it can be in a scroll view, with the image between texts, a row and fixed-height buttons:
    /// iOS gives the image the card's width (338 x 174.3 on a 402-point screen), whatever the other rows take.
    private struct Card: View {
        let picture: UIImage
        var enrolled = false
        var body: some View {
            VStack(spacing: 16) {
                if enrolled {
                    Color.purple.frame(height: 10).transition(.move(edge: .top))
                } else {
                    content.transition(.identity)
                }
            }
            .animation(nil, value: enrolled)
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .clipped()
            .background { RoundedRectangle(cornerRadius: 8).fill(Color.white).shadow(radius: 4, y: 4) }
        }

        private var content: some View {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Card title").font(.title3)
                        Text("A subtitle long enough to wrap onto a second line in the card on a phone.")
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Optional(Image(uiImage: picture))?.resizable().scaledToFit()
                        .frame(maxWidth: .infinity, minHeight: 120, alignment: .center)
                        .clipped()
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 12) {
                            Color.orange.frame(width: 32, height: 32)
                            Text("A benefit row").lineLimit(2).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    VStack(spacing: 12) {
                        Color.black.frame(maxWidth: .infinity).frame(height: 48)
                        Color.gray.frame(maxWidth: .infinity).frame(height: 48)
                        Text("Small print").lineLimit(2).fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.center)
                    }
                }
                .alert("Alert", isPresented: .constant(false)) {} message: { Text("Message") }
        }
    }

    @Test func scaledToFitImageInACardInAScrollView() throws {
        let picture = image(width: 547, height: 282)
        let hosted = Hosted(ScrollView {
            VStack(spacing: 0) {
                ZStack(alignment: .bottomLeading) {
                    StretchyHeader(space: "nowhere", recorder: MinYRecorder())
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                    VStack(alignment: .leading, spacing: 8) { Text("Header"); Text("Header subtitle") }.padding([.horizontal, .bottom], 16)
                }
                VStack(spacing: 0) {
                    VStack(spacing: 24) {
                        VStack(spacing: 16) {
                            Text("Hidden heading").frame(maxWidth: .infinity, alignment: .leading).frame(maxHeight: 0).clipped().opacity(0)
                            VStack(alignment: .leading, spacing: 16) { Card(picture: picture) }
                        }
                    }
                    .padding(.horizontal, 16).padding(.vertical, 24)
                }
            }
        }.ignoresSafeArea(edges: .top), size: CGSize(width: 402, height: 874), platform: platform())
        let frame = try imageFrame(hosted)
        #expect(abs(frame.width - 338) < 0.5)
        #expect(abs(frame.height - 338 * 282 / 547) < 0.5)
    }

    /// In a vertical scroll view, a stack is sized for its ideal height and places its views at their ideal
    /// heights too, as SwiftUI does: a flexible view beside the image (a gradient, `Color.clear`) keeps its ideal
    /// 10 points rather than taking the image's height when the stack is placed.
    @Test func flexibleSiblingInAScrollViewKeepsItsIdealHeight() throws {
        let picture = image(width: 547, height: 282)
        let hosted = Hosted(ScrollView {
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Above")
                        Image(uiImage: picture).resizable().scaledToFit()
                            .frame(maxWidth: .infinity, minHeight: 120, alignment: .center)
                        Text("Below")
                    }
                }
            }
            .padding(16)
        }, size: CGSize(width: 402, height: 874), platform: platform())
        let frame = try imageFrame(hosted)
        #expect(abs(frame.width - 370) < 0.5)
        #expect(abs(frame.height - 370 * 282 / 547) < 0.5)
        // The gradient is 10 points tall, from the padding down.
        let above = try #require(hosted.frame(of: "Above"))
        #expect(abs(above.minY - 26) < 0.5)
    }

    /// In a navigation controller, a UIKit scroll view adjusts its insets for the bars whatever its content's size;
    /// a SwiftUI one that ignores the top safe area doesn't, as on iOS.
    @Test func scrollViewInANavigationControllerIgnoringTheTopSafeArea() throws {
        try withSafeArea {
            Platforms.current = platform()
            UITheme.current = .iOS
            let recorder = MinYRecorder()
            let host = UIHostingController(rootView: ScrollView {
                VStack(spacing: 0) {
                    StretchyHeader(space: "nowhere", recorder: recorder)
                    Color.blue.frame(height: 1000)
                }
            }.ignoresSafeArea(edges: .top))
            let navigation = UINavigationController(rootViewController: host)
            navigation.setNavigationBarHidden(true, animated: false)
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
            window.rootViewController = navigation
            window.isHidden = false
            window.layoutIfNeeded()
            host.view.setNeedsLayout()
            host.view.layoutIfNeeded()
            var scroll: _ScrollHostView?
            func find(_ view: UIView) { if let s = view as? _ScrollHostView { scroll = s }; view.subviews.forEach(find) }
            find(host.view)
            #expect(scroll?.adjustedContentInset.top == 0)
            #expect(scroll?.contentOffset.y == 0)
            #expect(recorder.values.last == 0)
            window.isHidden = true
        }
    }
}
}
