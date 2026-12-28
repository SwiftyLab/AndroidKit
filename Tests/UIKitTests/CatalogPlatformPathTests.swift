import Foundation
import Testing
import UIKitPlatform
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct CatalogPlatformPathTests {
        @Test func catalogLookupSkipsUnavailableEntriesAndPrefersManifestOrder() throws {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            let folder = root.appendingPathComponent("Tour.xcassets/Stops.dataset")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: root) }
            try Data("Empty.xcassets\nTour.xcassets\n".utf8).write(to: root.appendingPathComponent("xcassets.txt"))
            let contents = #"{"data":[{"filename":"missing.txt"},{"filename":"stops.json"}]}"#
            try Data(contents.utf8).write(to: folder.appendingPathComponent("Contents.json"))
            let bytes = Data(#"["River","Hill"]"#.utf8)
            try bytes.write(to: folder.appendingPathComponent("stops.json"))
            try Data("fallback".utf8).write(to: root.appendingPathComponent("Stops"))
            let saved = Platforms.current
            Platforms.current = HeadlessPlatform(assetDirectory: root.path)
            defer { Platforms.current = saved }
            let asset = try #require(NSDataAsset(name: "Stops", bundle: .main))
            #expect(asset.typeIdentifier == "public.json" && asset.data == bytes)
        }

        @Test func replacingOneBundleRegistrationWarnsAndPreservesTheFallback() throws {
            let platform = HeadlessPlatform()
            let saved = Platforms.current
            Platforms.current = platform
            let name = UUID().uuidString
            defer {
                UINib.unregister(name: name, bundle: .main)
                UINib.unregister(name: name)
                Platforms.current = saved
            }
            UINib.register(name: name) { _ in ["default"] }
            UINib.register(name: name, bundle: .main) { _ in ["old"] }
            UINib.register(name: name, bundle: .main) { _ in ["updated"] }
            let nib = UINib(nibName: name, bundle: .main)
            #expect(nib.instantiate(withOwner: nil).first as? String == "updated")
            #expect(platform.logs.contains { $0.0 == .warning && $0.1.contains(name) && $0.1.contains(Bundle.main.bundlePath) })
            UINib.unregister(name: name, bundle: .main)
            #expect(UINib(nibName: name, bundle: nil).instantiate(withOwner: nil).first as? String == "default")
        }

        @Test func floatingBarMovesTheCustomIndicatorWithTheSelection() throws {
            useTestFonts()
            let previous = UITheme.current
            let source = UITheme._source.value
            defer {
                UITheme.current = previous
                UITheme._source.value = source
            }
            UITheme.current = .iOS
            let bar = UITabBar(frame: CGRect(x: 0, y: 0, width: 360, height: 92))
            let first = UITabBarItem(title: "Map", image: nil, tag: 1)
            let last = UITabBarItem(title: "Saved", image: nil, tag: 2)
            let marker = UIImage()
            bar.items = [first, last]
            bar.selectionIndicatorImage = marker
            bar.selectedItem = first
            bar.layoutIfNeeded()
            let images = bar.subviews.compactMap { $0 as? UIImageView }
            let indicator = try #require(images.first { $0.image === marker })
            let start = indicator.frame
            #expect(!indicator.isHidden && start.width > 0)
            bar.selectedItem = last
            bar.layoutIfNeeded()
            #expect(indicator.frame.minX > start.minX && indicator.frame.size == start.size)
        }

        @Test func recyclingTheSameEditorTwiceDefersOneResignation() {
            final class Editor: UIView {
                var resignations = 0
                override var canBecomeFirstResponder: Bool { true }
                override func resignFirstResponder() -> Bool {
                    resignations += 1
                    return super.resignFirstResponder()
                }
            }
            let previous = UIResponder._firstResponder
            defer { UIResponder._firstResponder = previous }
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 600))
            let editor = Editor(frame: window.bounds)
            window.addSubview(editor)
            #expect(editor.becomeFirstResponder())
            UIView._deferringResigns {
                editor.removeFromSuperview()
                window.addSubview(editor)
                editor.removeFromSuperview()
                #expect(editor.isFirstResponder && editor.resignations == 0)
            }
            #expect(!editor.isFirstResponder && editor.resignations == 1)
        }
    }
}

private extension UITheme.Colors {
    var catalogAccent: UITheme.Color { secondary }
}

extension SharedStateTests {
    @MainActor @Suite struct ThemeKeyPlatformPathTests {
        // A decoder that distinguishes dictionary keys from array indices when reading theme overrides.
        private struct NamedKeys: Decoder {
            let base: any Decoder
            var codingPath: [any CodingKey] { base.codingPath }
            var userInfo: [CodingUserInfoKey: Any] { base.userInfo }
            func unkeyedContainer() throws -> any UnkeyedDecodingContainer { try base.unkeyedContainer() }
            func singleValueContainer() throws -> any SingleValueDecodingContainer { try base.singleValueContainer() }
            func container<Key: CodingKey>(keyedBy type: Key.Type) throws -> KeyedDecodingContainer<Key> {
                let container = try base.container(keyedBy: type)
                for key in container.allKeys {
                    #expect(key.intValue == nil)
                    #expect(Key(intValue: 0) == nil)
                }
                return container
            }
        }

        private struct Preset: Decodable {
            let theme: UITheme
            init(from decoder: any Decoder) throws {
                theme = try UITheme(from: NamedKeys(base: decoder))
            }
        }

        @Test func customDecoderPreservesNamedThemeKeysAndUnregisteredColorFallsBackToPrimary() throws {
            let data = Data(#"{"base":"material"}"#.utf8)
            let preset = try JSONDecoder().decode(Preset.self, from: data)
            #expect(preset.theme == .material)
            let custom = UITheme.StyleColor(\.catalogAccent, opacity: 0.6)
            #expect(custom == UITheme.StyleColor(\.primary, opacity: 0.6))
        }
    }
}
