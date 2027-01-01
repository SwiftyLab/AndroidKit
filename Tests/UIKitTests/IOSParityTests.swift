import Testing
import UIKit

extension SharedStateTests {
    /// Runs the scenarios in Parity/ParityScenarios.swift and compares what UIKit gives with what iOS gave
    /// (Parity/IOSParityValues.swift, recorded by Scripts/record-ios-parity.sh on the iOS simulator).
    @MainActor @Suite struct IOSParityTests {
        /// One pixel at the coarser of the two screens' scales: frames that iOS snaps to its pixels may land a
        /// pixel away here. The scenarios keep everything else in whole points.
        static let pixel = 0.4

        @Test(arguments: ParityScenarios.all.map(\.name))
        func matchesIOS(_ name: String) throws {
            let scenario = try #require(ParityScenarios.all.first { $0.name == name })
            let recorded = try #require(IOSParityValues.recorded[name], "Record \(name) on iOS: Scripts/record-ios-parity.sh")
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
            window.rootViewController = UIViewController()
            window.isHidden = false
            defer { window.isHidden = true }
            let lines = scenario.run(window)
            #expect(lines.count == recorded.count, "\(name) records \(lines.count) values here and \(recorded.count) on iOS")
            for (here, ios) in zip(lines, recorded) {
                let key = "\(name) \(ios.prefix { $0 != " " })"
                if let limit = Self.knownDifferences[key] {
                    #expect(!Self.same(here, ios), "\(key) now matches iOS: remove it from knownDifferences (\(limit))")
                    continue
                }
                #expect(Self.same(here, ios), "\(name): iOS \(IOSParityValues.systemVersion) gives \"\(ios)\", AndroidKit \"\(here)\"")
            }
        }

        /// Lines that still differ from iOS, by scenario and key, each with the limit in docs/uikit/limits.md that
        /// says so. They're expected to differ: a fix that makes one match fails here, to take it off the list.
        static let knownDifferences: [String: String] = [
            "orthogonalSections centered.moved": "Layout details",
            "stackDistributions fillProportionally.380": "Layout details",
            "autoLayout fitting": "Fitting sizes of views without constraints",
            "autoLayout fitting.framed": "Fitting sizes of views without constraints",
            "autoLayout fitting.constraintBased": "Fitting sizes of views without constraints",
            "autoLayout fitting.switchIsIntrinsic": "Fitting sizes of views without constraints",
            "appearanceOrder addChild": "Appearance callbacks come at once",
            "appearanceOrder removeChild": "Appearance callbacks come at once",
            "appearanceOrder navigationShown": "Appearance callbacks come at once",
            "appearanceOrder push": "Appearance callbacks come at once",
            "appearanceOrder pop": "Appearance callbacks come at once",
            "appearanceOrder replace": "Appearance callbacks come at once",
        ]

        /// The same words, and numbers within a pixel.
        static func same(_ a: String, _ b: String) -> Bool {
            let x = tokens(a), y = tokens(b)
            guard x.count == y.count else { return false }
            for (p, q) in zip(x, y) {
                if let m = Double(p), let n = Double(q) {
                    if abs(m - n) > pixel { return false }
                } else if p != q {
                    return false
                }
            }
            return true
        }

        static func tokens(_ text: String) -> [String] {
            var result: [String] = [], current = ""
            for ch in text {
                if ch.isNumber || ch == "." || (ch == "-" && current.isEmpty) {
                    current.append(ch)
                } else {
                    if !current.isEmpty { result.append(current); current = "" }
                    if ch != " " { result.append(String(ch)) }
                }
            }
            if !current.isEmpty { result.append(current) }
            return result
        }

        @Test func tokensKeepWordsAndCompareNumbersWithinAPixel() {
            #expect(Self.same("fill [(0, 0, 59.33, 60)]", "fill [(0, 0, 59.43, 60)]"))
            #expect(!Self.same("fill [(0, 0, 59, 60)]", "fill [(0, 0, 60, 60)]"))
            #expect(!Self.same("direction true", "direction false"))
            #expect(!Self.same("offset -20", "offset 20"))
        }
    }
}
