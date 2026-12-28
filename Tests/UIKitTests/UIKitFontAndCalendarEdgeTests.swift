@testable import CoreText
import Foundation
import Testing
import TextEngine
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite(.serialized) struct UIKitFontAndCalendarEdgeTests {
        init() { useTestFonts() }

        @Test func fontPickerUsesSystemTypeWhenTheListedFamilyHasBeenUnregistered() throws {
            var source = try #require(_Fonts.collection.sources.first)
            source.family = "Platform Display"
            let previous = _CTFontSystem._collection
            defer { _CTFontSystem._collection = previous }
            _CTFontSystem._collection = FontCollection(sources: [source], defaultFamily: source.family)
            let config = UIFontPickerViewController.Configuration()
            config.includeFaces = false
            config.displayUsingSystemFont = false
            let picker = UIFontPickerViewController(configuration: config)
            picker.loadViewIfNeeded()
            let table = try #require(picker.view.subviews.compactMap { $0 as? UITableView }.first)
            let row = IndexPath(row: 0, section: 0)
            let before = picker.tableView(table, cellForRowAt: row)
            #expect(before.textLabel?.text == source.family)
            #expect(before.textLabel?.font?.familyName == source.family)
            _CTFontSystem._collection = previous
            try #require(UIFont(name: source.family, size: 17) == nil)
            let after = picker.tableView(table, cellForRowAt: row)
            #expect(after.textLabel?.text == source.family)
            #expect(after.textLabel?.font?.familyName == UIFont.systemFont(ofSize: 17).familyName)
            #expect(after.textLabel?.font?.pointSize == 17)
        }

        @Test func missingFacesMeasureAllRunsAtTheLargestSizeAndPreserveControlGlyphs() throws {
            let previous = _CTFontSystem._collection
            _CTFontSystem._collection = FontCollection(sources: [])
            defer { _CTFontSystem._collection = previous }
            let large = UIFont.systemFont(ofSize: 24)
            let small = UIFont.systemFont(ofSize: 12)
            let text = NSMutableAttributedString(string: "ABCD", attributes: [.font: small])
            text.addAttribute(.font, value: large, range: NSRange(location: 1, length: 2))
            let measured = _Text.layout(text, width: .infinity)
            #expect(measured.layout.size.x == 48)
            #expect(measured.layout.size.y == Float(large.lineHeight))
            #expect(measured.styles.isEmpty)
            let clipped = _Text.layout(text, width: 24, maximumLines: 1)
            #expect(clipped.layout.isTruncated && clipped.layout.size.x == 24)

            let storage = NSTextStorage(string: "A\nB", attributes: [.font: small])
            let manager = NSLayoutManager()
            storage.addLayoutManager(manager)
            manager.ensureGlyphs(forCharacterRange: NSRange(location: 0, length: storage.length))
            #expect(manager.glyph(at: 0) == 0)
            #expect(manager.glyph(at: 1) == 0xFFFF)
            #expect(manager.glyph(at: 2) == 0)
            let fragment = NSTextLayoutFragment()
            fragment._adopt(measured, width: .infinity, text: text)
            #expect(fragment.state == .layoutAvailable)
            #expect(fragment.textLineFragments.isEmpty)
            #expect(fragment.layoutFragmentFrame.size == .zero)
        }

        @Test func alternateYearAndStandaloneMonthPatternsKeepBothWheelComponentsSelectable() throws {
            let grid = _CalendarGridView(frame: CGRect(x: 0, y: 0, width: 350, height: 410))
            let source = _MonthYearSource(grid: grid)
            let wheels = UIPickerView()
            for identifier in ["zh_CN@calendar=chinese", "ko_KR@calendar=dangi", "ru_RU", "fi_FI", "en_US"] {
                let locale = Locale(identifier: identifier)
                var calendar = Calendar(identifier: .gregorian)
                calendar.locale = locale
                grid.calendar = calendar
                let counts = (0..<2).map { source.pickerView(wheels, numberOfRowsInComponent: $0) }
                #expect(counts.sorted() == [12, 9999])
                let month = try #require(counts.firstIndex(of: 12))
                let year = 1 - month
                #expect(source.pickerView(wheels, titleForRow: 0, forComponent: month) == calendar.standaloneMonthSymbols.first)
                #expect(source.pickerView(wheels, titleForRow: 2025, forComponent: year) == "2026")
                let picker = UIDatePicker()
                picker.calendar = calendar
                picker.locale = locale
                picker.datePickerMode = .date
                let date = _DatePickerWheels(picker: picker)
                #expect(date.columns.count == 3)
                #expect(date.columns.contains(.year) && date.columns.contains(.day) && date.columns.contains(.month))
            }
        }
    }
}
