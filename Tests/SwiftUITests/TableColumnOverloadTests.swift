import Foundation
import Testing
@testable import SwiftUI

/// A row with a property of each type iOS has its own `TableColumn(_:value:content:)` for.
private struct ProbeRow: Identifiable {
    let id = UUID()
    var vInt: Int
    var oInt: Int?
    var vInt8: Int8
    var oInt8: Int8?
    var vInt16: Int16
    var oInt16: Int16?
    var vInt32: Int32
    var oInt32: Int32?
    var vInt64: Int64
    var oInt64: Int64?
    var vUInt: UInt
    var oUInt: UInt?
    var vUInt8: UInt8
    var oUInt8: UInt8?
    var vUInt16: UInt16
    var oUInt16: UInt16?
    var vUInt32: UInt32
    var oUInt32: UInt32?
    var vUInt64: UInt64
    var oUInt64: UInt64?
    var vDouble: Double
    var oDouble: Double?
    var vFloat: Float
    var oFloat: Float?
    var vDate: Date
    var oDate: Date?
    var vUUID: UUID
    var oUUID: UUID?
    var vString: String
    var oString: String?
    var vBool: Bool
    var oBool: Bool?
}

/// Every title kind with every value type of iOS's concrete `TableColumn(_:value:content:)` overloads must compile
/// against the generic forms here, without ambiguity.
@MainActor @Suite struct TableColumnOverloadTests {
    @Test func everyConcreteValueTypeCompiles() {
        let rows: [ProbeRow] = []
        let order = Binding.constant([KeyPathComparator<ProbeRow>]())
        let title = "Title"
        let resource = LocalizedStringResource("Resource")
        _ = Table(rows, sortOrder: order) {
            TableColumn("Key", value: \.vInt) { _ in Text("x") }
            TableColumn(Text("Text"), value: \.vInt) { _ in Text("x") }
            TableColumn(title, value: \.vInt) { _ in Text("x") }
            TableColumn(resource, value: \.vInt) { _ in Text("x") }
            TableColumn("Key", value: \.oInt) { _ in Text("x") }
            TableColumn(Text("Text"), value: \.oInt) { _ in Text("x") }
            TableColumn(title, value: \.oInt) { _ in Text("x") }
            TableColumn(resource, value: \.oInt) { _ in Text("x") }
        }
        _ = Table(rows, sortOrder: order) {
            TableColumn("Key", value: \.vInt8) { _ in Text("x") }
            TableColumn(Text("Text"), value: \.vInt8) { _ in Text("x") }
            TableColumn(title, value: \.vInt8) { _ in Text("x") }
            TableColumn(resource, value: \.vInt8) { _ in Text("x") }
            TableColumn("Key", value: \.oInt8) { _ in Text("x") }
            TableColumn(Text("Text"), value: \.oInt8) { _ in Text("x") }
            TableColumn(title, value: \.oInt8) { _ in Text("x") }
            TableColumn(resource, value: \.oInt8) { _ in Text("x") }
        }
        _ = Table(rows, sortOrder: order) {
            TableColumn("Key", value: \.vInt16) { _ in Text("x") }
            TableColumn(Text("Text"), value: \.vInt16) { _ in Text("x") }
            TableColumn(title, value: \.vInt16) { _ in Text("x") }
            TableColumn(resource, value: \.vInt16) { _ in Text("x") }
            TableColumn("Key", value: \.oInt16) { _ in Text("x") }
            TableColumn(Text("Text"), value: \.oInt16) { _ in Text("x") }
            TableColumn(title, value: \.oInt16) { _ in Text("x") }
            TableColumn(resource, value: \.oInt16) { _ in Text("x") }
        }
        _ = Table(rows, sortOrder: order) {
            TableColumn("Key", value: \.vInt32) { _ in Text("x") }
            TableColumn(Text("Text"), value: \.vInt32) { _ in Text("x") }
            TableColumn(title, value: \.vInt32) { _ in Text("x") }
            TableColumn(resource, value: \.vInt32) { _ in Text("x") }
            TableColumn("Key", value: \.oInt32) { _ in Text("x") }
            TableColumn(Text("Text"), value: \.oInt32) { _ in Text("x") }
            TableColumn(title, value: \.oInt32) { _ in Text("x") }
            TableColumn(resource, value: \.oInt32) { _ in Text("x") }
        }
        _ = Table(rows, sortOrder: order) {
            TableColumn("Key", value: \.vInt64) { _ in Text("x") }
            TableColumn(Text("Text"), value: \.vInt64) { _ in Text("x") }
            TableColumn(title, value: \.vInt64) { _ in Text("x") }
            TableColumn(resource, value: \.vInt64) { _ in Text("x") }
            TableColumn("Key", value: \.oInt64) { _ in Text("x") }
            TableColumn(Text("Text"), value: \.oInt64) { _ in Text("x") }
            TableColumn(title, value: \.oInt64) { _ in Text("x") }
            TableColumn(resource, value: \.oInt64) { _ in Text("x") }
        }
        _ = Table(rows, sortOrder: order) {
            TableColumn("Key", value: \.vUInt) { _ in Text("x") }
            TableColumn(Text("Text"), value: \.vUInt) { _ in Text("x") }
            TableColumn(title, value: \.vUInt) { _ in Text("x") }
            TableColumn(resource, value: \.vUInt) { _ in Text("x") }
            TableColumn("Key", value: \.oUInt) { _ in Text("x") }
            TableColumn(Text("Text"), value: \.oUInt) { _ in Text("x") }
            TableColumn(title, value: \.oUInt) { _ in Text("x") }
            TableColumn(resource, value: \.oUInt) { _ in Text("x") }
        }
        _ = Table(rows, sortOrder: order) {
            TableColumn("Key", value: \.vUInt8) { _ in Text("x") }
            TableColumn(Text("Text"), value: \.vUInt8) { _ in Text("x") }
            TableColumn(title, value: \.vUInt8) { _ in Text("x") }
            TableColumn(resource, value: \.vUInt8) { _ in Text("x") }
            TableColumn("Key", value: \.oUInt8) { _ in Text("x") }
            TableColumn(Text("Text"), value: \.oUInt8) { _ in Text("x") }
            TableColumn(title, value: \.oUInt8) { _ in Text("x") }
            TableColumn(resource, value: \.oUInt8) { _ in Text("x") }
        }
        _ = Table(rows, sortOrder: order) {
            TableColumn("Key", value: \.vUInt16) { _ in Text("x") }
            TableColumn(Text("Text"), value: \.vUInt16) { _ in Text("x") }
            TableColumn(title, value: \.vUInt16) { _ in Text("x") }
            TableColumn(resource, value: \.vUInt16) { _ in Text("x") }
            TableColumn("Key", value: \.oUInt16) { _ in Text("x") }
            TableColumn(Text("Text"), value: \.oUInt16) { _ in Text("x") }
            TableColumn(title, value: \.oUInt16) { _ in Text("x") }
            TableColumn(resource, value: \.oUInt16) { _ in Text("x") }
        }
        _ = Table(rows, sortOrder: order) {
            TableColumn("Key", value: \.vUInt32) { _ in Text("x") }
            TableColumn(Text("Text"), value: \.vUInt32) { _ in Text("x") }
            TableColumn(title, value: \.vUInt32) { _ in Text("x") }
            TableColumn(resource, value: \.vUInt32) { _ in Text("x") }
            TableColumn("Key", value: \.oUInt32) { _ in Text("x") }
            TableColumn(Text("Text"), value: \.oUInt32) { _ in Text("x") }
            TableColumn(title, value: \.oUInt32) { _ in Text("x") }
            TableColumn(resource, value: \.oUInt32) { _ in Text("x") }
        }
        _ = Table(rows, sortOrder: order) {
            TableColumn("Key", value: \.vUInt64) { _ in Text("x") }
            TableColumn(Text("Text"), value: \.vUInt64) { _ in Text("x") }
            TableColumn(title, value: \.vUInt64) { _ in Text("x") }
            TableColumn(resource, value: \.vUInt64) { _ in Text("x") }
            TableColumn("Key", value: \.oUInt64) { _ in Text("x") }
            TableColumn(Text("Text"), value: \.oUInt64) { _ in Text("x") }
            TableColumn(title, value: \.oUInt64) { _ in Text("x") }
            TableColumn(resource, value: \.oUInt64) { _ in Text("x") }
        }
        _ = Table(rows, sortOrder: order) {
            TableColumn("Key", value: \.vDouble) { _ in Text("x") }
            TableColumn(Text("Text"), value: \.vDouble) { _ in Text("x") }
            TableColumn(title, value: \.vDouble) { _ in Text("x") }
            TableColumn(resource, value: \.vDouble) { _ in Text("x") }
            TableColumn("Key", value: \.oDouble) { _ in Text("x") }
            TableColumn(Text("Text"), value: \.oDouble) { _ in Text("x") }
            TableColumn(title, value: \.oDouble) { _ in Text("x") }
            TableColumn(resource, value: \.oDouble) { _ in Text("x") }
        }
        _ = Table(rows, sortOrder: order) {
            TableColumn("Key", value: \.vFloat) { _ in Text("x") }
            TableColumn(Text("Text"), value: \.vFloat) { _ in Text("x") }
            TableColumn(title, value: \.vFloat) { _ in Text("x") }
            TableColumn(resource, value: \.vFloat) { _ in Text("x") }
            TableColumn("Key", value: \.oFloat) { _ in Text("x") }
            TableColumn(Text("Text"), value: \.oFloat) { _ in Text("x") }
            TableColumn(title, value: \.oFloat) { _ in Text("x") }
            TableColumn(resource, value: \.oFloat) { _ in Text("x") }
        }
        _ = Table(rows, sortOrder: order) {
            TableColumn("Key", value: \.vDate) { _ in Text("x") }
            TableColumn(Text("Text"), value: \.vDate) { _ in Text("x") }
            TableColumn(title, value: \.vDate) { _ in Text("x") }
            TableColumn(resource, value: \.vDate) { _ in Text("x") }
            TableColumn("Key", value: \.oDate) { _ in Text("x") }
            TableColumn(Text("Text"), value: \.oDate) { _ in Text("x") }
            TableColumn(title, value: \.oDate) { _ in Text("x") }
            TableColumn(resource, value: \.oDate) { _ in Text("x") }
        }
        _ = Table(rows, sortOrder: order) {
            TableColumn("Key", value: \.vUUID) { _ in Text("x") }
            TableColumn(Text("Text"), value: \.vUUID) { _ in Text("x") }
            TableColumn(title, value: \.vUUID) { _ in Text("x") }
            TableColumn(resource, value: \.vUUID) { _ in Text("x") }
            TableColumn("Key", value: \.oUUID) { _ in Text("x") }
            TableColumn(Text("Text"), value: \.oUUID) { _ in Text("x") }
            TableColumn(title, value: \.oUUID) { _ in Text("x") }
            TableColumn(resource, value: \.oUUID) { _ in Text("x") }
        }
        _ = Table(rows, sortOrder: order) {
            TableColumn("Key", value: \.vString) { _ in Text("x") }
            TableColumn(Text("Text"), value: \.vString) { _ in Text("x") }
            TableColumn(title, value: \.vString) { _ in Text("x") }
            TableColumn(resource, value: \.vString) { _ in Text("x") }
            TableColumn("Key", value: \.oString) { _ in Text("x") }
            TableColumn(Text("Text"), value: \.oString) { _ in Text("x") }
            TableColumn(title, value: \.oString) { _ in Text("x") }
            TableColumn(resource, value: \.oString) { _ in Text("x") }
        }
        _ = Table(rows, sortOrder: order) {
            TableColumn("Key", value: \.vBool) { _ in Text("x") }
            TableColumn(Text("Text"), value: \.vBool) { _ in Text("x") }
            TableColumn(title, value: \.vBool) { _ in Text("x") }
            TableColumn(resource, value: \.vBool) { _ in Text("x") }
            TableColumn("Key", value: \.oBool) { _ in Text("x") }
            TableColumn(Text("Text"), value: \.oBool) { _ in Text("x") }
            TableColumn(title, value: \.oBool) { _ in Text("x") }
            TableColumn(resource, value: \.oBool) { _ in Text("x") }
        }
    }
}
