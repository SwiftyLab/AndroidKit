import Foundation
import Testing
@testable import UIKitFoundationShims

@Suite struct PluralInflectionRulesTests {
    private typealias Plurals = _LocalizedPlurals

    @Test func inflectedFormsRespectRegionFractionAndTeenExceptions() throws {
        let names = ["one", "two", "few", "many", "other"]
        let forms = Dictionary(uniqueKeysWithValues: names.map { ($0, $0 + " %1$@") })
        let cases: [(String, [String: String])] = [
            ("pt_PT", ["1": "one", "1.0": "other", "0": "other"]),
            ("pt_BR", ["0": "one", "1": "one", "2": "other"]),
            ("it", ["1": "one", "1.0": "other", "1000000": "many"]),
            ("hy", ["1.8": "one", "2": "other"]),
            ("hi", ["0.9": "one", "1": "one", "1.1": "other"]),
            ("ak", ["0": "one", "1": "one", "1.2": "other"]),
            ("si", ["0.1": "one", "1": "one", "2": "other"]),
            ("da", ["0.2": "one", "1.2": "one", "2": "other"]),
            ("is", ["21": "one", "11": "other", "1.10": "one", "1.11": "other"]),
            ("mk", ["21": "one", "11": "other", "1.1": "one", "0.11": "other"]),
            ("fil", ["2": "one", "4": "other", "5": "one", "1.4": "other", "2.5": "one"]),
            ("ru", ["21": "one", "24": "few", "12": "many", "1.0": "other"]),
            ("pl", ["22": "few", "12": "many", "1.2": "other"]),
            ("sk", ["1": "one", "4": "few", "4.0": "many"]),
            ("hr", ["1": "one", "21": "one", "24": "few", "14": "other", "0.31": "one", "0.22": "few", "0.12": "other"]),
            ("lt", ["21": "one", "22": "few", "11": "other", "0.1": "many"]),
            ("lv", ["21": "one", "1.21": "one", "2.1": "one", "2.32": "other"]),
            ("ro", ["1": "one", "0": "few", "101": "few", "20": "other"]),
            ("he", ["1": "one", "0.2": "one", "2": "two", "2.0": "other"]),
            ("ga", ["4": "few", "8": "many", "12": "other"]),
            ("mt", ["5": "few", "15": "many", "100": "other"]),
            ("gd", ["11": "one", "12": "two", "13": "few", "20": "other"]),
            ("en", ["1": "one", "1.0": "other"]),
            ("zz", ["1": "one", "7": "other"])
        ]
        for (language, examples) in cases {
            let entry: [String: Any] = ["NSStringLocalizedFormatKey": "%1$#@count@", "count": forms]
            let rule = Plurals.Rule(entry: entry, language: language)
            for (text, expected) in examples {
                let expanded = Plurals.expand(rule) { index in
                    #expect(index == 0)
                    return Plurals.operands(text)
                }
                #expect(expanded == expected + " %1$@", "\(language) \(text)")
                #expect(Plurals.fill(expanded, locale: nil, arguments: [text]) == expected + " " + text)
            }
        }
    }

    @Test func sparseRulesFallBackWithoutConsumingTheNextArgument() {
        let keys = ["other", "many", "few", "two", "one", "zero"]
        for index in keys.indices {
            let choices = Dictionary(uniqueKeysWithValues: keys[index...].map { ($0, $0) })
            let entry: [String: Any] = ["NSStringLocalizedFormatKey": "%#@count@ %2$@", "count": choices]
            let rule = Plurals.Rule(entry: entry, language: "en")
            #expect(Plurals.expand(rule) { _ in nil } == keys[index] + " %2$@")
        }
        let entry: [String: Any] = ["NSStringLocalizedFormatKey": "%#@count@", "count": ["few": "several"]]
        #expect(Plurals.expand(.init(entry: entry, language: "en")) { _ in .init(integer: 1) } == "several")
    }

    @Test func variableWidthTextUsesLargestNumericWidthAtEitherLevel() {
        let key = "NSStringVariableWidthRuleType"
        let widths = [key: ["9": "Sale", "100": "Seasonal sale", "other": "fallback"]]
        #expect(Plurals.expand(.init(entry: widths, language: "en")) { _ in nil } == "Seasonal sale")
        let nested: [String: Any] = ["NSStringLocalizedFormatKey": "%#@caption@", "caption": widths]
        #expect(Plurals.expand(.init(entry: nested, language: "en")) { _ in nil } == "Seasonal sale")
        #expect(Plurals.expand(.init(entry: [key: ["bad": "ignored"]], language: "en")) { _ in nil }.isEmpty)
        #expect(Plurals.expand(.init(entry: [:], language: "en")) { _ in nil }.isEmpty)
    }
}
