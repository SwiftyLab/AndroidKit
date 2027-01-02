import Foundation
import FoundationNetworking
import Testing
@testable import SwiftUI
@testable import UIKit

private struct DocumentHover: CustomHoverEffect {
    typealias Body = DocumentHover
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct ControlLabelJourneyTests {
    @Test func controlGroupsKeepActionsWiredAcrossLabelAndIconVariants() async {
        let key = LocalizedStringKey("Move")
        let name = String("Copy")
        let resource = LocalizedStringResource("Delete")
        let image = SwiftUI.ImageResource(name: "file", bundle: .main)
        var count = 0
        let action = { Button(String("Apply"), role: .destructive) { count += 1 } }
        let groups = [
            AnyView(ControlGroup(key, content: action)),
            AnyView(ControlGroup(resource, content: action)),
            AnyView(ControlGroup(name, content: action)),
            AnyView(ControlGroup(key, systemImage: "folder", content: action)),
            AnyView(ControlGroup(resource, systemImage: "folder", content: action)),
            AnyView(ControlGroup(name, systemImage: "folder", content: action)),
            AnyView(ControlGroup(key, image: image, content: action)),
            AnyView(ControlGroup(resource, image: image, content: action)),
            AnyView(ControlGroup(name, image: image, content: action))
        ]
        for (index, group) in groups.enumerated() {
            let host = Hosted(group.hoverEffect(HoverEffect(DocumentHover())))
            await host.tap(text: "Apply")
            #expect(count == index + 1)
        }
    }

    @Test func dynamicFormattedLabelsShowTheSameNumericValueAsText() async throws {
        let number = IntegerFormatStyle<Int>.number.locale(Locale(identifier: "en_US"))
        let price = NumberFormatter()
        price.locale = Locale(identifier: "en_US")
        price.minimumFractionDigits = 2
        let content = GroupBox(String("Catalog")) {
            VStack {
                LabeledContent(String("Title")) { Text("Map") }
                LabeledContent(String("Language"), value: String("English"))
                LabeledContent(LocalizedStringResource("Country"), value: "Canada")
                LabeledContent(LocalizedStringKey("Pages"), value: 105, format: number)
                LabeledContent(String("Illustrations"), value: 9, format: number)
                LabeledContent(LocalizedStringResource("Year"), value: 2025, format: number)
                Text(105, format: number)
                Text(NSNumber(value: 1.25), formatter: price)
            }
        }
        let hosted = Hosted(content)
        #expect(hosted.texts.filter { $0 == "105" }.count == 2)
        for value in ["Catalog", "Map", "English", "Canada", "Pages", "9", "2,025", "1.25"] {
            #expect(hosted.texts.contains(value))
        }
        let pages = try #require(hosted.frame(of: "Pages"))
        let year = try #require(hosted.frame(of: "Year"))
        #expect(pages.midY < year.midY)
    }

    @Test func dynamicImageAndColorLabelsRetainTheirBindingsAndVisibility() async {
        let icon = SwiftUI.ImageResource(name: "book", bundle: .main)
        let native = State(initialValue: UIColor.blue.cgColor)
        let tint = State(initialValue: Color.blue)
        let flag = State(initialValue: true)
        let rgb = ColorPicker(String("Paper"), selection: native.projectedValue)
        let color = ColorPicker(String("Ink"), selection: tint.projectedValue, supportsOpacity: false)
        let destination = URL(fileURLWithPath: "/Books/help")
        var visited: [URL] = []
        let host = Hosted(VStack {
            Label(String("Cover"), image: icon)
            rgb
            color
            Toggle(String("Print"), isOn: flag.projectedValue)
            Link(String("Help"), destination: destination)
        }.environment(\.openURL, OpenURLAction { url in visited.append(url); return .handled }))
        await host.settle()
        #expect(host.texts == ["Cover", "Paper", "Ink", "Print", "Help"])
        rgb.selection.wrappedValue = .red
        color.selection.wrappedValue = .orange
        #expect(native.wrappedValue == UIColor.red.cgColor)
        #expect(tint.wrappedValue.uiColor == UIColor.orange)
        await host.tap(text: "Help")
        #expect(visited == [destination])
    }

    @Test func progressAndImagePlaceholdersShowBeforeDataIsAvailable() async {
        let address = URL(fileURLWithPath: "/Books/cover")
        let request = URLRequest(url: address)
        let urlImage = AsyncImage(url: address, scale: 2)
        let requestImage = AsyncImage(request: request, scale: 2)
        #expect(urlImage.request?.url == requestImage.request?.url)
        #expect(urlImage.scale == 2 && requestImage.scale == 2)
        let host = Hosted(VStack {
            ProgressView(String("Importing"))
            ProgressView(LocalizedStringKey("Reading"), value: 2.0, total: 8)
            AsyncImage(url: nil) { image in image.resizable() } placeholder: { Text("No cover") }
        })
        await host.settle()
        #expect(host.texts.contains("Importing") && host.texts.contains("Reading"))
        #expect(host.texts.contains("No cover"))
        #expect(host.all(UIProgressView.self).first?.progress == 0.25)
    }
}
}
