import Foundation
import Testing
@testable import UIKit

/// A data source and delegate with fixed rows that records selections.
@MainActor private final class Rows: NSObject, UIPickerViewDataSource, UIPickerViewDelegate {
    var counts: [Int]
    var selections: [(row: Int, component: Int)] = []
    init(_ counts: [Int]) { self.counts = counts }
    func numberOfComponents(in pickerView: UIPickerView) -> Int { counts.count }
    func pickerView(_ pickerView: UIPickerView, numberOfRowsInComponent component: Int) -> Int { counts[component] }
    func pickerView(_ pickerView: UIPickerView, titleForRow row: Int, forComponent component: Int) -> String? { "\(component)-\(row)" }
    func pickerView(_ pickerView: UIPickerView, didSelectRow row: Int, inComponent component: Int) { selections.append((row, component)) }
}

/// Supplies its own row views, widths and heights, and records what it was handed to reuse.
@MainActor private final class ViewRows: NSObject, UIPickerViewDataSource, UIPickerViewDelegate {
    var reused: [UIView] = []
    var made = 0
    func numberOfComponents(in pickerView: UIPickerView) -> Int { 2 }
    func pickerView(_ pickerView: UIPickerView, numberOfRowsInComponent component: Int) -> Int { 100 }
    func pickerView(_ pickerView: UIPickerView, widthForComponent component: Int) -> CGFloat { component == 0 ? 100 : 60 }
    func pickerView(_ pickerView: UIPickerView, rowHeightForComponent component: Int) -> CGFloat { 40 }
    func pickerView(_ pickerView: UIPickerView, viewForRow row: Int, forComponent component: Int, reusing view: UIView?) -> UIView {
        if let view {
            reused.append(view)
            view.tag = row
            return view
        }
        made += 1
        let v = UIView()
        v.tag = row
        return v
    }
}

@MainActor private final class LabelledRows: NSObject, UIPickerViewDataSource, UIPickerViewAccessibilityDelegate {
    func numberOfComponents(in pickerView: UIPickerView) -> Int { 1 }
    func pickerView(_ pickerView: UIPickerView, numberOfRowsInComponent component: Int) -> Int { 5 }
    func pickerView(_ pickerView: UIPickerView, titleForRow row: Int, forComponent component: Int) -> String? { ["Red", "Green", "Blue", "Cyan", "Pink"][row] }
    func pickerView(_ pickerView: UIPickerView, accessibilityLabelForComponent component: Int) -> String? { "Color" }
}

@MainActor private func makePicker(_ source: NSObject & UIPickerViewDataSource & UIPickerViewDelegate)
    -> (UIWindow, UIPickerView, ScrollTouchDriver) {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 600))
    window.isHidden = false
    let picker = UIPickerView(frame: CGRect(x: 0, y: 100, width: 320, height: 216))
    picker.dataSource = source
    picker.delegate = source
    window.addSubview(picker)
    window.layoutIfNeeded()
    return (window, picker, ScrollTouchDriver(window: window))
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct PickerViewTests {
    @Test func reportsComponentsRowsAndDefaultSizes() {
        let rows = Rows([10, 3])
        let (_, picker, _) = makePicker(rows)
        #expect(picker.numberOfComponents == 2)
        #expect(picker.numberOfRows(inComponent: 0) == 10)
        #expect(picker.numberOfRows(inComponent: 1) == 3)
        // lint-allow: removed: asking about a component the picker doesn't have ends the app, as on iOS (MisuseMatchesIOSTests)
        #expect(picker.selectedRow(inComponent: 0) == 0)
        let size = picker.rowSize(forComponent: 0)
        #expect(size.height == 32)
        // The width is shared between the components.
        #expect(abs(size.width - (320 - 16 - 5) / 2) < 0.5)
        #expect(picker.intrinsicContentSize == CGSize(width: 320, height: 216))
        // The centred row shows its title.
        let label = picker.view(forRow: 0, forComponent: 0) as? UILabel
        #expect(label?.text == "0-0")
    }

    @Test func selectRowMovesTheWheelWithoutCallingTheDelegate() {
        let rows = Rows([10])
        let (_, picker, _) = makePicker(rows)
        picker.selectRow(4, inComponent: 0, animated: false)
        #expect(picker.selectedRow(inComponent: 0) == 4)
        let wheel = picker._wheels[0]
        #expect(wheel.centeredRow == 4)
        #expect(rows.selections.isEmpty)
        // lint-allow: removed: as on iOS, a row past the end leaves the selection as it was, where it used to clamp
        picker.selectRow(50, inComponent: 0, animated: false)
        #expect(picker.selectedRow(inComponent: 0) == 4)
        picker.selectRow(9, inComponent: 0, animated: false)
        #expect(picker.selectedRow(inComponent: 0) == 9)
        // The centred row's view sits in the middle of the wheel, unscaled; neighbours shrink and fade.
        let center = picker.view(forRow: 9, forComponent: 0)!
        let neighbour = picker.view(forRow: 8, forComponent: 0)!
        #expect(abs(wheel.convert(center.center, to: picker).y - 108) < 0.5)
        #expect(center.transform.d > 0.99)
        #expect(neighbour.transform.d < center.transform.d)
        #expect(neighbour.alpha < center.alpha)
        #expect(picker.view(forRow: 0, forComponent: 0) == nil)
    }

    @Test func selectionSurvivesReloadAndClamps() {
        let rows = Rows([10])
        let (_, picker, _) = makePicker(rows)
        picker.selectRow(7, inComponent: 0, animated: false)
        rows.counts = [5]
        picker.reloadComponent(0)
        #expect(picker.numberOfRows(inComponent: 0) == 5)
        #expect(picker.selectedRow(inComponent: 0) == 4)
        rows.counts = [5, 8]
        picker.reloadAllComponents()
        #expect(picker.numberOfComponents == 2)
        #expect(picker.selectedRow(inComponent: 1) == 0)
    }

    @Test func selectionBeforeLayoutShowsOnceSized() {
        let rows = Rows([20])
        let picker = UIPickerView()
        picker.dataSource = rows
        picker.delegate = rows
        picker.selectRow(12, inComponent: 0, animated: false)
        picker.frame = CGRect(x: 0, y: 0, width: 320, height: 216)
        picker.layoutIfNeeded()
        #expect(picker._wheels[0].centeredRow == 12)
        #expect((picker.view(forRow: 12, forComponent: 0) as? UILabel)?.text == "0-12")
    }

    @Test func dragSnapsToARowAndReportsIt() {
        let rows = Rows([30])
        let (_, picker, driver) = makePicker(rows)
        let wheel = picker._wheels[0]
        // Drag up by about two and a half rows, slowly, and let go.
        driver.drag(from: CGPoint(x: 160, y: 250), to: CGPoint(x: 160, y: 170), steps: 20, duration: 1, pause: 0.2)
        driver.runFrames(wheel)
        let offset = wheel.contentOffset.y
        let row = wheel.centeredRow
        #expect(row >= 2 && row <= 3)
        #expect(abs(offset - wheel.offset(forRow: row)) < 0.01)
        #expect(picker.selectedRow(inComponent: 0) == row)
        #expect(rows.selections.count == 1)
        #expect(rows.selections.first?.row == row)
    }

    @Test func flingDeceleratesOntoARow() {
        let rows = Rows([200])
        let (_, picker, driver) = makePicker(rows)
        let wheel = picker._wheels[0]
        driver.drag(from: CGPoint(x: 160, y: 300), to: CGPoint(x: 160, y: 150), steps: 6, duration: 0.06)
        driver.runFrames(wheel)
        let row = wheel.centeredRow
        #expect(row > 5)
        #expect(abs(wheel.contentOffset.y - wheel.offset(forRow: row)) < 0.01)
        #expect(rows.selections.last?.row == row)
    }

    @Test func tappingARowTurnsTheWheelToIt() {
        let rows = Rows([30])
        let (_, picker, driver) = makePicker(rows)
        let wheel = picker._wheels[0]
        // One row below the centre.
        driver.tap(CGPoint(x: 160, y: 100 + 108 + 32))
        driver.runFrames(wheel)
        #expect(picker.selectedRow(inComponent: 0) == 1)
        #expect(rows.selections.map(\.row) == [1])
    }

    @Test func delegateViewsAreReusedAndSized() {
        let rows = ViewRows()
        let (_, picker, _) = makePicker(rows)
        #expect(picker.rowSize(forComponent: 0) == CGSize(width: 100, height: 40))
        #expect(picker.rowSize(forComponent: 1) == CGSize(width: 60, height: 40))
        // Components with explicit widths are centred.
        let total: CGFloat = 100 + 60 + 5
        #expect(abs(picker._componentFrame(0).minX - (320 - total) / 2) < 1)
        let first = picker.view(forRow: 0, forComponent: 0)
        #expect(first?.tag == 0)
        #expect(first?.bounds.size == CGSize(width: 100, height: 40))
        picker.selectRow(50, inComponent: 0, animated: false)
        let made = rows.made
        picker.selectRow(80, inComponent: 0, animated: false)
        // Rows that left were handed back for new ones.
        #expect(!rows.reused.isEmpty)
        #expect(rows.made == made)
        #expect(picker.view(forRow: 80, forComponent: 0)?.tag == 80)
    }

    @Test func componentsAreAdjustableForAccessibility() {
        let rows = LabelledRows()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 600))
        window.isHidden = false
        let picker = UIPickerView(frame: CGRect(x: 0, y: 0, width: 320, height: 216))
        picker.dataSource = rows
        window.addSubview(picker)
        picker.delegate = rows
        window.layoutIfNeeded()
        let wheel = picker._wheels[0]
        #expect(wheel.isAccessibilityElement)
        #expect(wheel.accessibilityTraits.contains(.adjustable))
        #expect(wheel.accessibilityLabel == "Color")
        #expect(wheel.accessibilityValue == "Red, 1 of 5")
        wheel.accessibilityIncrement()
        #expect(picker.selectedRow(inComponent: 0) == 1)
        #expect(wheel.accessibilityValue == "Green, 2 of 5")
        wheel.accessibilityDecrement()
        wheel.accessibilityDecrement()
        #expect(picker.selectedRow(inComponent: 0) == 0)
    }

    @Test func aWheelOutlivingItsPickerIsHarmless() {
        let rows = Rows([10])
        var wheel: _PickerWheel?
        do {
            let (_, picker, _) = makePicker(rows)
            wheel = picker._wheels[0]
            picker.removeFromSuperview()
        }
        #expect(wheel?.picker == nil)
        // Settling, layout and accessibility don't reach the gone picker.
        wheel?.setContentOffset(CGPoint(x: 0, y: 40), animated: false)
        wheel?.scrollViewDidEndDecelerating(wheel!)
        wheel?.setNeedsLayout()
        wheel?.layoutIfNeeded()
        #expect(wheel?.accessibilityValue == nil)
        wheel?.accessibilityIncrement()
    }
}
}
