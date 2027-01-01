import SwiftUI

/// SwiftUI's color filters and blur on one sample, each with its own control, and a strip of fixed examples below.
struct SwiftUIGraphicsFiltersDemo: View {
    @State private var blur = 0.0
    @State private var opaqueBlur = false
    @State private var brightness = 0.0
    @State private var contrast = 1.0
    @State private var saturation = 1.0
    @State private var grayscale = 0.0
    @State private var hue = 0.0
    @State private var inverted = false
    @State private var multiplied = false
    @State private var luminanceToAlpha = false
    @State private var grouped = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                sample
                    .blur(radius: blur, opaque: opaqueBlur)
                    .brightness(brightness)
                    .contrast(contrast)
                    .saturation(saturation)
                    .grayscale(grayscale)
                    .hueRotation(.degrees(hue))
                    .modifier(Toggled(isOn: inverted) { $0.colorInvert() })
                    .modifier(Toggled(isOn: multiplied) { $0.colorMultiply(.yellow) })
                    .modifier(Toggled(isOn: luminanceToAlpha) { $0.luminanceToAlpha() })
                    .frame(maxWidth: .infinity)
                    .frame(height: 180)
                    .accessibilityIdentifier("filters.sample")
                slider("Blur radius", value: $blur, in: 0...20, format: "%.0f pt")
                Toggle("Opaque blur", isOn: $opaqueBlur)
                slider("Brightness", value: $brightness, in: -1...1, format: "%.2f")
                slider("Contrast", value: $contrast, in: 0...3, format: "%.2f")
                slider("Saturation", value: $saturation, in: 0...3, format: "%.2f")
                slider("Grayscale", value: $grayscale, in: 0...1, format: "%.2f")
                slider("Hue rotation", value: $hue, in: 0...360, format: "%.0f°")
                Toggle("Invert colors", isOn: $inverted)
                Toggle("Multiply by yellow", isOn: $multiplied)
                Toggle("Luminance to alpha", isOn: $luminanceToAlpha)
                Button("Reset") { reset() }
                Divider()
                Text("Fixed examples").font(.headline)
                examples
                Divider()
                Text("Half opacity, overlapping circles").font(.headline)
                Toggle("Compositing group", isOn: $grouped)
                circles
                    .modifier(Toggled(isOn: grouped) { $0.compositingGroup() })
                    .opacity(0.5)
                    .frame(height: 90)
                    .accessibilityIdentifier("filters.group")
            }
            .padding()
        }
        .navigationTitle("Filters")
    }

    private var sample: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 20)
                .fill(LinearGradient(colors: [.red, .orange, .yellow, .green, .blue, .purple], startPoint: .leading, endPoint: .trailing))
            HStack(spacing: 12) {
                Circle().fill(Color.white).frame(width: 50, height: 50)
                Rectangle().fill(Color.black).frame(width: 50, height: 50)
                Text("Filters").font(.title).bold().foregroundColor(.white)
            }
        }
        .padding(12)
    }

    private var circles: some View {
        HStack(spacing: -30) {
            Circle().fill(Color.red).frame(width: 80, height: 80)
            Circle().fill(Color.blue).frame(width: 80, height: 80)
            Circle().fill(Color.green).frame(width: 80, height: 80)
        }
        .frame(maxWidth: .infinity)
    }

    private var examples: some View {
        let tile = RoundedRectangle(cornerRadius: 8)
            .fill(LinearGradient(colors: [.red, .yellow, .blue], startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: 60, height: 60)
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 76))], spacing: 12) {
            example("Original") { tile }
            example("Blur 4") { tile.blur(radius: 4) }
            example("Opaque blur 4") { tile.blur(radius: 4, opaque: true) }
            example("Bright +0.3") { tile.brightness(0.3) }
            example("Contrast 2") { tile.contrast(2) }
            example("Saturation 0") { tile.saturation(0) }
            example("Grayscale 0.5") { tile.grayscale(0.5) }
            example("Hue 180°") { tile.hueRotation(.degrees(180)) }
            example("Inverted") { tile.colorInvert() }
            example("× yellow") { tile.colorMultiply(.yellow) }
            example("Luminance α") { tile.luminanceToAlpha() }
            example("Blur in effect") { tile.visualEffect { effect, _ in effect.blur(radius: 2).grayscale(1) } }
        }
    }

    private func example<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 4) {
            content().frame(width: 70, height: 70)
            Text(title).font(.caption2).lineLimit(1)
        }
    }

    private func slider(_ title: String, value: Binding<Double>, in range: ClosedRange<Double>, format: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title)
                Spacer()
                Text(String(format: format, value.wrappedValue)).monospacedDigit().foregroundColor(.secondary)
            }
            Slider(value: value, in: range)
        }
    }

    private func reset() {
        blur = 0; opaqueBlur = false; brightness = 0; contrast = 1; saturation = 1; grayscale = 0; hue = 0
        inverted = false; multiplied = false; luminanceToAlpha = false
    }
}

/// Applies `transform` only when `isOn`.
private struct Toggled<Output: View>: ViewModifier {
    let isOn: Bool
    let transform: (AnyView) -> Output

    init(isOn: Bool, transform: @escaping (AnyView) -> Output) {
        self.isOn = isOn
        self.transform = transform
    }

    func body(content: Content) -> some View {
        if isOn { transform(AnyView(content)) } else { content }
    }
}
