import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

extension SwiftUISharedStateTests {
    @MainActor @Suite struct PluralLabelSceneFlowTests {
        @Test func packedPluralRulesReachTheLabelsInAHostedListOfCounts() throws {
            let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".bundle")
            defer { try? FileManager.default.removeItem(at: path) }
            let resources = path.appendingPathComponent("en.lproj")
            try FileManager.default.createDirectory(at: resources, withIntermediateDirectories: true)
            func store(_ values: [String: Any], at url: URL) throws {
                try PropertyListSerialization.data(fromPropertyList: values, format: .xml, options: 0).write(to: url)
            }
            try store(["CFBundleIdentifier": "org.example.spaces", "CFBundleDevelopmentRegion": "en"],
                      at: path.appendingPathComponent("Info.plist"))
            let entry: [String: Any] = [
                "NSStringLocalizedFormatKey": "%#@spots@",
                "spots": ["NSStringFormatSpecTypeKey": "NSStringPluralRuleType", "NSStringFormatValueTypeKey": "lld",
                          "one": "%lld space", "other": "%lld spaces"]
            ]
            try store(["%lld spaces": "%lld spaces"], at: resources.appendingPathComponent("Localizable.strings"))
            try store(["%lld spaces": entry], at: resources.appendingPathComponent("Localizable.androidkit-plurals"))
            let bundle = try #require(Bundle(url: path))
            func spaces(_ count: Int) -> Text {
                let key: LocalizedStringKey = "\(count) spaces"
                return Text(key, bundle: bundle)
            }
            let host = Hosted(VStack {
                spaces(0)
                spaces(1)
                spaces(12)
            })
            #expect(host.frames(of: "0 spaces").count == 1)
            #expect(host.frames(of: "1 space").count == 1)
            #expect(host.frames(of: "12 spaces").count == 1)
            #expect(host.frames(of: "1 spaces").isEmpty)
        }
    }
}
