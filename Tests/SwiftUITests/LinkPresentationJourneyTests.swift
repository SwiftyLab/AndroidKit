import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

extension SwiftUISharedStateTests {
@MainActor @Suite struct LinkPresentationJourneyTests {
    private func verify<Items: RandomAccessCollection>(
        _ links: [ShareLink<Items, Never, Never, DefaultShareLinkLabel>],
        expected: [Items.Element]
    ) where Items.Element: Transferable & Equatable {
        let names = ["Export", "Send", "Forward", "Publish", "Share"]
        for (index, link) in links.enumerated() {
            #expect(Array(link.items) == expected)
            #expect(link.subject?.plainString(in: EnvironmentValues()) == "Reading")
            #expect(link.message?.plainString(in: EnvironmentValues()) == "Recommended")
            let hosted = Hosted(link)
            #expect(hosted.texts.contains(names[index]))
        }
    }

    @Test func shareSheetsPreserveThePayloadAcrossTitleAndCollectionOverloads() async throws {
        let strings = ["Notes", "Reviews"]
        let links = [URL(fileURLWithPath: "/Books/Notes"), URL(fileURLWithPath: "/Books/Reviews")]
        let text = Text("Send")
        let title = String("Publish")
        let resource = LocalizedStringResource("Export")
        let key = LocalizedStringKey("Forward")
        let subject = Text("Reading"), message = Text("Recommended")
        let textBatch: [ShareLink<[String], Never, Never, DefaultShareLinkLabel>] = [
            ShareLink(resource, items: strings, subject: subject, message: message),
            ShareLink(text, items: strings, subject: subject, message: message),
            ShareLink(key, items: strings, subject: subject, message: message),
            ShareLink(title, items: strings, subject: subject, message: message),
            ShareLink(items: strings, subject: subject, message: message)
        ]
        verify(textBatch, expected: strings)
        let linkBatch: [ShareLink<[URL], Never, Never, DefaultShareLinkLabel>] = [
            ShareLink(resource, items: links, subject: subject, message: message),
            ShareLink(text, items: links, subject: subject, message: message),
            ShareLink(key, items: links, subject: subject, message: message),
            ShareLink(title, items: links, subject: subject, message: message),
            ShareLink(items: links, subject: subject, message: message)
        ]
        verify(linkBatch, expected: links)
        let singleText: [ShareLink<CollectionOfOne<String>, Never, Never, DefaultShareLinkLabel>] = [
            ShareLink(resource, item: strings[0], subject: subject, message: message),
            ShareLink(text, item: strings[0], subject: subject, message: message),
            ShareLink(key, item: strings[0], subject: subject, message: message),
            ShareLink(title, item: strings[0], subject: subject, message: message),
            ShareLink(item: strings[0], subject: subject, message: message)
        ]
        verify(singleText, expected: [strings[0]])
        let singleLink: [ShareLink<CollectionOfOne<URL>, Never, Never, DefaultShareLinkLabel>] = [
            ShareLink(resource, item: links[0], subject: subject, message: message),
            ShareLink(text, item: links[0], subject: subject, message: message),
            ShareLink(key, item: links[0], subject: subject, message: message),
            ShareLink(title, item: links[0], subject: subject, message: message),
            ShareLink(item: links[0], subject: subject, message: message)
        ]
        verify(singleLink, expected: [links[0]])

        let hosted = Hosted(linkBatch[0])
        await hosted.settle()
        await hosted.tap(text: "Export")
        await hosted.settle(until: { hosted.controller.presentedViewController is UIActivityViewController })
        let sheet = try #require(hosted.controller.presentedViewController as? UIActivityViewController)
        let items = try #require(Mirror(reflecting: sheet).children.first { $0.label == "_items" }?.value as? [Any])
        #expect(items.first as? String == "Recommended")
        let sources = items.compactMap { $0 as? _SubjectActivityItem }
        #expect(sources.first?.subject == "Reading")
        let urls = items.compactMap { ($0 as? _SubjectActivityItem)?.item as? URL ?? $0 as? URL }
        #expect(urls == links)
        await hosted.finishTransitions()
        if let chooser = sheet.presentedViewController as? UIAlertController {
            let cancel = try #require(chooser.actions.first { $0.style == .cancel })
            chooser._perform(cancel)
        } else if sheet.presentingViewController != nil {
            sheet._finish(completed: false)
        }
        await hosted.finishTransitions()
        #expect(hosted.controller.presentedViewController == nil)
    }

    @Test func sharePreviewsAttachImagesAndIconsOnlyWhenRequested() {
        let title = String("Issue")
        let icon = Data([1]), image = Data([2, 3])
        let full = SharePreview(title, image: image, icon: icon)
        let badge = SharePreview(title, icon: icon)
        let cover = SharePreview(title, image: image)
        let plain = SharePreview(title)
        let batch = ["One", "Two"]
        let url = URL(fileURLWithPath: "/Books/One")
        let first = ShareLink(LocalizedStringResource("Export"), item: url, preview: full)
        let second = ShareLink(Text("Publish"), item: url, preview: badge)
        let third = ShareLink(LocalizedStringKey("Send"), item: url, preview: cover)
        let last = ShareLink(title, item: url, preview: plain)
        #expect(first.preview?(url).image == image && first.preview?(url).icon == icon)
        #expect(second.preview?(url).icon == icon && third.preview?(url).image == image)
        #expect(last.preview?(url).title.plainString(in: EnvironmentValues()) == title)
        let titled = Hosted(VStack {
            first
            second
            third
            last
            ShareLink(item: url, preview: plain)
        })
        for name in ["Export", "Publish", "Send", "Issue", "Share"] {
            #expect(titled.texts.contains(name))
        }
        let custom = Hosted(VStack {
            ShareLink(items: batch) { Text("Titles") }
            ShareLink(items: [url]) { Text("Files") }
            ShareLink(item: url) { Text("File") }
            ShareLink(item: url, preview: badge) { Text("Badge") }
            ShareLink(String("All"), items: batch, preview: { _ in full })
        })
        for name in ["Titles", "Files", "File", "Badge", "All"] {
            #expect(custom.texts.contains(name))
        }
    }
}
}
