#if canImport(Glibc)
import Glibc
#elseif canImport(Android)
import Android
#endif
import Foundation

// The nw_* C API's DNS-SD parts: TXT records (over `NWTXTRecord`), browse and advertise descriptors, browsers (over
// `NWBrowser`, which browses through Android's `NsdManager`), their results, and Bonjour endpoints and listener
// advertising (over `NWEndpoint.service` and `NWListener.service`).

extension NWCObject: OS_nw_txt_record, OS_nw_browse_descriptor, OS_nw_browse_result, OS_nw_browser, OS_nw_advertise_descriptor {}

// MARK: TXT records

/// A C TXT record: the record, and whether it reads as a dictionary (every entry has a key, and no key repeats).
struct NWCTXTRecord {
    var record: NWTXTRecord
    var isDictionary: Bool
    /// The bytes it was made from, for a record that isn't a dictionary.
    var bytes: Data?

    var data: Data { bytes ?? record.data }
}

public var nw_txt_record_find_key_invalid: nw_txt_record_find_key_t { nw_txt_record_find_key_t(0) }
public var nw_txt_record_find_key_not_present: nw_txt_record_find_key_t { nw_txt_record_find_key_t(1) }
public var nw_txt_record_find_key_no_value: nw_txt_record_find_key_t { nw_txt_record_find_key_t(2) }
public var nw_txt_record_find_key_empty_value: nw_txt_record_find_key_t { nw_txt_record_find_key_t(3) }
public var nw_txt_record_find_key_non_empty_value: nw_txt_record_find_key_t { nw_txt_record_find_key_t(4) }

private func txtBox(_ object: nw_txt_record_t, _ function: String = #function) -> NWCObject { nwBox(object, as: NWCTXTRecord.self, function) }

private func txtValue(_ object: nw_txt_record_t, _ function: String = #function) -> NWCTXTRecord { nwUnwrap(object, as: NWCTXTRecord.self, function) }

/// Whether the wire bytes are a dictionary: length-prefixed strings, each with a non-empty key, no key twice.
private func txtBytesAreDictionary(_ data: Data) -> Bool {
    var keys = Set<String>()
    var i = data.startIndex
    while i < data.endIndex {
        let length = Int(data[i])
        i += 1
        guard length > 0, i + length <= data.endIndex else { return false }
        let entry = data[i..<(i + length)]
        let keyBytes = entry.prefix { $0 != UInt8(ascii: "=") }
        guard !keyBytes.isEmpty, let key = String(data: Data(keyBytes), encoding: .utf8),
              keys.insert(key.lowercased()).inserted else { return false }
        i += length
    }
    return true
}

/// What the callbacks get for a value with no bytes: a valid pointer, read for 0 bytes.
nonisolated(unsafe) private let emptyBytes: UnsafeMutablePointer<UInt8> = {
    let pointer = UnsafeMutablePointer<UInt8>.allocate(capacity: 1)
    pointer.initialize(to: 0)
    return pointer
}()

private func txtKey(_ key: UnsafePointer<CChar>) -> String? {
    let text = String(cString: key)
    guard !text.isEmpty, !text.contains("="), text.utf8.allSatisfy({ $0 >= 0x20 && $0 <= 0x7E }) else { return nil }
    return text
}

private func findKey(_ entry: NWTXTRecord.Entry?) -> nw_txt_record_find_key_t {
    switch entry {
    case nil: nw_txt_record_find_key_not_present
    case .some(.none): nw_txt_record_find_key_no_value
    case .some(.empty): nw_txt_record_find_key_empty_value
    case .some(.string), .some(.data): nw_txt_record_find_key_non_empty_value
    }
}

@discardableResult public func nw_txt_record_create_dictionary() -> nw_txt_record_t {
    NWCObject(NWCTXTRecord(record: NWTXTRecord(), isDictionary: true, bytes: nil))
}

@discardableResult public func nw_txt_record_create_with_bytes(_ txt_bytes: UnsafePointer<UInt8>, _ txt_len: Int) -> nw_txt_record_t {
    let data = Data(bytes: txt_bytes, count: max(0, txt_len))
    let dictionary = txtBytesAreDictionary(data)
    return NWCObject(NWCTXTRecord(record: NWTXTRecord(data), isDictionary: dictionary, bytes: dictionary ? nil : data))
}

@discardableResult public func nw_txt_record_copy(_ txt_record: nw_txt_record_t?) -> nw_txt_record_t? {
    txt_record.map { NWCObject(txtValue($0)) }
}

@discardableResult public func nw_txt_record_is_dictionary(_ txt_record: nw_txt_record_t) -> Bool { txtValue(txt_record).isDictionary }

@discardableResult public func nw_txt_record_get_key_count(_ txt_record: nw_txt_record_t?) -> Int {
    guard let txt_record else { return 0 }
    let value = txtValue(txt_record)
    return value.isDictionary ? value.record.count : 0
}

@discardableResult public func nw_txt_record_is_equal(_ left: nw_txt_record_t?, _ right: nw_txt_record_t?) -> Bool {
    switch (left, right) {
    case (nil, nil): return true
    case (let a?, let b?): return txtValue(a).data == txtValue(b).data
    default: return false
    }
}

@discardableResult public func nw_txt_record_find_key(_ txt_record: nw_txt_record_t, _ key: UnsafePointer<CChar>) -> nw_txt_record_find_key_t {
    let value = txtValue(txt_record)
    guard value.isDictionary, let key = txtKey(key) else { return nw_txt_record_find_key_invalid }
    return findKey(value.record.getEntry(for: key))
}

/// Sets `key` to the bytes, to an empty value (`value_len` 0), or to no value (`value` nil). False for a record
/// that isn't a dictionary or a key that can't be one (empty, with `=`, or not printable ASCII).
@discardableResult public func nw_txt_record_set_key(_ txt_record: nw_txt_record_t, _ key: UnsafePointer<CChar>,
                                                     _ value: UnsafePointer<UInt8>?, _ value_len: Int) -> Bool {
    let box = txtBox(txt_record)
    guard (box.value as? NWCTXTRecord)?.isDictionary == true, let key = txtKey(key) else { return false }
    let entry: NWTXTRecord.Entry = value.map { NWTXTRecord.Entry(Data(bytes: $0, count: max(0, value_len))) } ?? .none
    var changed = false
    box.mutate(NWCTXTRecord.self) { changed = $0.record.setEntry(entry, for: key) }
    return changed
}

@discardableResult public func nw_txt_record_remove_key(_ txt_record: nw_txt_record_t, _ key: UnsafePointer<CChar>) -> Bool {
    let box = txtBox(txt_record)
    guard (box.value as? NWCTXTRecord)?.isDictionary == true, let key = txtKey(key) else { return false }
    var removed = false
    box.mutate(NWCTXTRecord.self) { removed = $0.record.removeEntry(key: key) }
    return removed
}

/// Calls the block with the key's value; returns what the block returns.
@discardableResult public func nw_txt_record_access_key(_ txt_record: nw_txt_record_t, _ key: UnsafePointer<CChar>,
                                                        _ access_value: @escaping nw_txt_record_access_key_t) -> Bool {
    let value = txtValue(txt_record)
    guard value.isDictionary, let name = txtKey(key) else { return access_value(key, nw_txt_record_find_key_invalid, nil, 0) }
    let entry = value.record.getEntry(for: name)
    guard let bytes = entry?.data, !bytes.isEmpty else { return access_value(key, findKey(entry), nil, 0) }
    return bytes.withUnsafeBytes { raw in
        access_value(key, findKey(entry), raw.bindMemory(to: UInt8.self).baseAddress, raw.count)
    }
}

/// Calls the block with each key and value, in order, until it returns false; true when it saw them all.
@discardableResult public func nw_txt_record_apply(_ txt_record: nw_txt_record_t, _ applier: @escaping nw_txt_record_applier_t) -> Bool {
    let value = txtValue(txt_record)
    guard value.isDictionary else { return false }
    for (key, entry) in value.record {
        let bytes = entry.data ?? Data()
        let goOn = key.withCString { name in
            bytes.withUnsafeBytes { raw -> Bool in
                applier(name, findKey(entry), raw.bindMemory(to: UInt8.self).baseAddress ?? UnsafePointer(emptyBytes), raw.count)
            }
        }
        if !goOn { return false }
    }
    return true
}

/// Calls the block with the record's wire bytes; returns what the block returns.
@discardableResult public func nw_txt_record_access_bytes(_ txt_record: nw_txt_record_t, _ access_bytes: @escaping nw_txt_record_access_bytes_t) -> Bool {
    let bytes = txtValue(txt_record).data
    return bytes.withUnsafeBytes { raw in
        access_bytes(raw.bindMemory(to: UInt8.self).baseAddress ?? UnsafePointer(emptyBytes), raw.count)
    }
}

// MARK: Bonjour endpoints

@discardableResult public func nw_endpoint_create_bonjour_service(_ name: UnsafePointer<CChar>, _ type: UnsafePointer<CChar>,
                                                                  _ domain: UnsafePointer<CChar>) -> nw_endpoint_t {
    NWEndpoint.service(name: String(cString: name), type: String(cString: type), domain: String(cString: domain), interface: nil).nwObject
}

private func serviceField(_ endpoint: nw_endpoint_t, _ field: String, _ function: String = #function) -> UnsafePointer<CChar> {
    guard let box = endpoint as? NWCObject, case .service(let name, let type, let domain, _) = NWEndpoint(nwObject: endpoint) else {
        fatalError("\(function): \(endpoint) isn't a Bonjour service endpoint")
    }
    return box.cString("bonjour." + field, field == "name" ? name : field == "type" ? type : domain)
}

@discardableResult public func nw_endpoint_get_bonjour_service_name(_ endpoint: nw_endpoint_t) -> UnsafePointer<CChar> { serviceField(endpoint, "name") }
@discardableResult public func nw_endpoint_get_bonjour_service_type(_ endpoint: nw_endpoint_t) -> UnsafePointer<CChar> { serviceField(endpoint, "type") }
@discardableResult public func nw_endpoint_get_bonjour_service_domain(_ endpoint: nw_endpoint_t) -> UnsafePointer<CChar> { serviceField(endpoint, "domain") }

/// The TXT record a browser that included TXT records last saw for the service; nil for other endpoints.
@discardableResult public func nw_endpoint_copy_txt_record(_ endpoint: nw_endpoint_t) -> nw_txt_record_t? {
    NWEndpoint(nwObject: endpoint).txtRecord.map { NWCObject(NWCTXTRecord(record: $0, isDictionary: true, bytes: nil)) }
}

// MARK: Browse descriptors and browsers

/// What a C browser looks for.
struct NWCBrowseDescriptor {
    var type: String
    var domain: String?
    var includeTXTRecord = false
    var applicationService: String?

    var descriptor: NWBrowser.Descriptor {
        if let applicationService { return .applicationService(name: applicationService) }
        return includeTXTRecord ? .bonjourWithTXTRecord(type: type, domain: domain) : .bonjour(type: type, domain: domain)
    }
}

@discardableResult public func nw_browse_descriptor_create_bonjour_service(_ type: UnsafePointer<CChar>, _ domain: UnsafePointer<CChar>?) -> nw_browse_descriptor_t {
    NWCObject(NWCBrowseDescriptor(type: String(cString: type), domain: domain.map { String(cString: $0) }))
}

/// A Wi-Fi Aware service: a browser for one fails, as `NWBrowser` does (Android's service discovery doesn't browse
/// them).
@discardableResult public func nw_browse_descriptor_create_application_service(_ application_service_name: UnsafePointer<CChar>) -> nw_browse_descriptor_t {
    NWCObject(NWCBrowseDescriptor(type: "", domain: nil, applicationService: String(cString: application_service_name)))
}

@discardableResult public func nw_browse_descriptor_get_bonjour_service_type(_ descriptor: nw_browse_descriptor_t) -> UnsafePointer<CChar> {
    nwBox(descriptor, as: NWCBrowseDescriptor.self).cString("type", nwUnwrap(descriptor, as: NWCBrowseDescriptor.self).type)
}

@discardableResult public func nw_browse_descriptor_get_bonjour_service_domain(_ descriptor: nw_browse_descriptor_t) -> UnsafePointer<CChar>? {
    nwUnwrap(descriptor, as: NWCBrowseDescriptor.self).domain.map { nwBox(descriptor, as: NWCBrowseDescriptor.self).cString("domain", $0) }
}

@discardableResult public func nw_browse_descriptor_get_application_service_name(_ descriptor: nw_browse_descriptor_t) -> UnsafePointer<CChar>? {
    nwUnwrap(descriptor, as: NWCBrowseDescriptor.self).applicationService.map {
        nwBox(descriptor, as: NWCBrowseDescriptor.self).cString("application", $0)
    }
}

@discardableResult public func nw_browse_descriptor_get_include_txt_record(_ descriptor: nw_browse_descriptor_t) -> Bool {
    nwUnwrap(descriptor, as: NWCBrowseDescriptor.self).includeTXTRecord
}

public func nw_browse_descriptor_set_include_txt_record(_ descriptor: nw_browse_descriptor_t, _ include_txt_record: Bool) {
    nwBox(descriptor, as: NWCBrowseDescriptor.self).mutate(NWCBrowseDescriptor.self) { $0.includeTXTRecord = include_txt_record }
}

public var nw_browser_state_invalid: nw_browser_state_t { nw_browser_state_t(0) }
public var nw_browser_state_ready: nw_browser_state_t { nw_browser_state_t(1) }
public var nw_browser_state_failed: nw_browser_state_t { nw_browser_state_t(2) }
public var nw_browser_state_cancelled: nw_browser_state_t { nw_browser_state_t(3) }
public var nw_browser_state_waiting: nw_browser_state_t { nw_browser_state_t(4) }

public var nw_browse_result_change_invalid: Int { 0 }
public var nw_browse_result_change_identical: Int { 1 }
public var nw_browse_result_change_result_added: Int { 2 }
public var nw_browse_result_change_result_removed: Int { 4 }
public var nw_browse_result_change_interface_added: Int { 8 }
public var nw_browse_result_change_interface_removed: Int { 16 }
public var nw_browse_result_change_txt_record_changed: Int { 32 }

/// A C browser: the browser, its queue and what it was made with.
final class NWCBrowser: @unchecked Sendable {
    let browser: NWBrowser
    let descriptor: nw_browse_descriptor_t
    let parameters: nw_parameters_t
    var queue: DispatchQueue?

    init(descriptor: nw_browse_descriptor_t, parameters: nw_parameters_t) {
        self.descriptor = descriptor
        self.parameters = parameters
        browser = NWBrowser(for: nwUnwrap(descriptor, as: NWCBrowseDescriptor.self).descriptor, using: nwUnwrap(parameters))
    }
}

/// A C browse result: nil stands for "no result", the other side of an addition or a removal.
struct NWCBrowseResult {
    var result: NWBrowser.Result?
}

private func browserBox(_ object: nw_browser_t, _ function: String = #function) -> NWCBrowser { nwUnwrap(object, function) }

@discardableResult public func nw_browser_create(_ descriptor: nw_browse_descriptor_t, _ parameters: nw_parameters_t?) -> nw_browser_t {
    let copy = NWCObject(nwUnwrap(descriptor, as: NWCBrowseDescriptor.self))
    return NWCObject(NWCBrowser(descriptor: copy, parameters: parameters ?? NWCObject(NWParameters())))
}

public func nw_browser_set_queue(_ browser: nw_browser_t, _ queue: dispatch_queue_t) { browserBox(browser).queue = queue }

public func nw_browser_start(_ browser: nw_browser_t) {
    let box = browserBox(browser)
    guard let queue = box.queue else { fatalError("nw_browser_start: call nw_browser_set_queue first") }
    box.browser.start(queue: queue)
}

public func nw_browser_cancel(_ browser: nw_browser_t) { browserBox(browser).browser.cancel() }

@discardableResult public func nw_browser_copy_browse_descriptor(_ browser: nw_browser_t) -> nw_browse_descriptor_t {
    NWCObject(nwUnwrap(browserBox(browser).descriptor, as: NWCBrowseDescriptor.self))
}

@discardableResult public func nw_browser_copy_parameters(_ browser: nw_browser_t) -> nw_parameters_t { browserBox(browser).parameters }

public func nw_browser_set_state_changed_handler(_ browser: nw_browser_t, _ state_changed_handler: nw_browser_state_changed_handler_t?) {
    guard let state_changed_handler else {
        browserBox(browser).browser.stateUpdateHandler = nil
        return
    }
    let block = NWCBlock(state_changed_handler)
    browserBox(browser).browser.stateUpdateHandler = { state in
        switch state {
        case .setup: block.call(nw_browser_state_invalid, nil)
        case .ready: block.call(nw_browser_state_ready, nil)
        case .waiting(let error): block.call(nw_browser_state_waiting, error.nwObject)
        case .failed(let error): block.call(nw_browser_state_failed, error.nwObject)
        case .cancelled: block.call(nw_browser_state_cancelled, nil)
        }
    }
}

/// Calls the handler once for each change, with the result before and after it (an empty result for the missing
/// side of an addition or removal); `batch_complete` is true for the last change of a batch.
public func nw_browser_set_browse_results_changed_handler(_ browser: nw_browser_t, _ handler: nw_browser_browse_results_changed_handler_t?) {
    guard let handler else {
        browserBox(browser).browser.browseResultsChangedHandler = nil
        return
    }
    let block = NWCBlock(handler)
    browserBox(browser).browser.browseResultsChangedHandler = { _, changes in
        let pairs: [(NWBrowser.Result?, NWBrowser.Result?)] = changes.compactMap { change in
            switch change {
            case .identical: nil
            case .added(let result): (nil, result)
            case .removed(let result): (result, nil)
            case .changed(let old, let new, _): (old, new)
            }
        }
        for (i, pair) in pairs.enumerated() {
            block.call(NWCObject(NWCBrowseResult(result: pair.0)), NWCObject(NWCBrowseResult(result: pair.1)), i == pairs.count - 1)
        }
    }
}

private func browseResult(_ object: nw_browse_result_t, _ function: String = #function) -> NWBrowser.Result? {
    nwUnwrap(object, as: NWCBrowseResult.self, function).result
}

@discardableResult public func nw_browse_result_copy_endpoint(_ result: nw_browse_result_t) -> nw_endpoint_t {
    guard let found = browseResult(result) else { fatalError("nw_browse_result_copy_endpoint: the result is empty") }
    return found.endpoint.nwObject
}

@discardableResult public func nw_browse_result_copy_txt_record_object(_ result: nw_browse_result_t) -> nw_txt_record_t? {
    guard case .bonjour(let record) = browseResult(result)?.metadata else { return nil }
    return NWCObject(NWCTXTRecord(record: record, isDictionary: true, bytes: nil))
}

/// 0: Android doesn't say which interfaces a service was seen on.
@discardableResult public func nw_browse_result_get_interfaces_count(_ result: nw_browse_result_t) -> Int { browseResult(result)?.interfaces.count ?? 0 }

public func nw_browse_result_enumerate_interfaces(_ result: nw_browse_result_t, _ enumerator: (nw_interface_t) -> Bool) {
    for interface in browseResult(result)?.interfaces ?? [] where !enumerator(NWCObject(interface)) { return }
}

@discardableResult public func nw_browse_result_get_changes(_ old_result: nw_browse_result_t?, _ new_result: nw_browse_result_t?) -> nw_browse_result_change_t {
    let old = old_result.flatMap { browseResult($0) }, new = new_result.flatMap { browseResult($0) }
    switch (old, new) {
    case (nil, nil): return nw_browse_result_change_t(nw_browse_result_change_invalid)
    case (nil, _?): return nw_browse_result_change_t(nw_browse_result_change_result_added)
    case (_?, nil): return nw_browse_result_change_t(nw_browse_result_change_result_removed)
    case (let a?, let b?):
        var changes = 0
        if a.metadata != b.metadata { changes |= nw_browse_result_change_txt_record_changed }
        if !Set(b.interfaces).subtracting(a.interfaces).isEmpty { changes |= nw_browse_result_change_interface_added }
        if !Set(a.interfaces).subtracting(b.interfaces).isEmpty { changes |= nw_browse_result_change_interface_removed }
        return nw_browse_result_change_t(changes == 0 ? nw_browse_result_change_identical : changes)
    }
}

// MARK: Advertising

/// A service a C listener is advertised as.
struct NWCAdvertiseDescriptor {
    var name: String?
    var type: String
    var domain: String?
    var txtRecord: Data?
    var noAutoRename = false
}

@discardableResult public func nw_advertise_descriptor_create_bonjour_service(_ name: UnsafePointer<CChar>?, _ type: UnsafePointer<CChar>,
                                                                              _ domain: UnsafePointer<CChar>?) -> nw_advertise_descriptor_t? {
    let kind = String(cString: type)
    guard !kind.isEmpty else { return nil }
    return NWCObject(NWCAdvertiseDescriptor(name: name.map { String(cString: $0) }, type: kind, domain: domain.map { String(cString: $0) }))
}

public func nw_advertise_descriptor_set_txt_record(_ advertise_descriptor: nw_advertise_descriptor_t, _ txt_record: UnsafeRawPointer?, _ txt_length: Int) {
    let data = txt_record.map { Data(bytes: $0, count: max(0, txt_length)) }
    nwBox(advertise_descriptor, as: NWCAdvertiseDescriptor.self).mutate(NWCAdvertiseDescriptor.self) { $0.txtRecord = data }
}

public func nw_advertise_descriptor_set_txt_record_object(_ advertise_descriptor: nw_advertise_descriptor_t, _ txt_record: nw_txt_record_t?) {
    let data = txt_record.map { txtValue($0).data }
    nwBox(advertise_descriptor, as: NWCAdvertiseDescriptor.self).mutate(NWCAdvertiseDescriptor.self) { $0.txtRecord = data }
}

@discardableResult public func nw_advertise_descriptor_copy_txt_record_object(_ advertise_descriptor: nw_advertise_descriptor_t) -> nw_txt_record_t? {
    nwUnwrap(advertise_descriptor, as: NWCAdvertiseDescriptor.self).txtRecord.map { data in
        let dictionary = txtBytesAreDictionary(data)
        return NWCObject(NWCTXTRecord(record: NWTXTRecord(data), isDictionary: dictionary, bytes: dictionary ? nil : data))
    }
}

public func nw_advertise_descriptor_set_no_auto_rename(_ advertise_descriptor: nw_advertise_descriptor_t, _ no_auto_rename: Bool) {
    nwBox(advertise_descriptor, as: NWCAdvertiseDescriptor.self).mutate(NWCAdvertiseDescriptor.self) { $0.noAutoRename = no_auto_rename }
}

@discardableResult public func nw_advertise_descriptor_get_no_auto_rename(_ advertise_descriptor: nw_advertise_descriptor_t) -> Bool {
    nwUnwrap(advertise_descriptor, as: NWCAdvertiseDescriptor.self).noAutoRename
}

/// Advertises the listener as the service (once it's ready), or stops advertising it.
public func nw_listener_set_advertise_descriptor(_ listener: nw_listener_t, _ advertise_descriptor: nw_advertise_descriptor_t?) {
    let target: NWListener = nwUnwrap(listener, as: NWCListener.self).listener
    guard let advertise_descriptor else {
        target.service = nil
        return
    }
    let wanted = nwUnwrap(advertise_descriptor, as: NWCAdvertiseDescriptor.self)
    var service = NWListener.Service(name: wanted.name, type: wanted.type, domain: wanted.domain, txtRecord: wanted.txtRecord)
    service.noAutoRename = wanted.noAutoRename
    target.service = service
}

/// Calls the handler with the endpoint the listener was advertised as (`added` true) and when it's withdrawn.
public func nw_listener_set_advertised_endpoint_changed_handler(_ listener: nw_listener_t, _ handler: nw_listener_advertised_endpoint_changed_handler_t?) {
    let target: NWListener = nwUnwrap(listener, as: NWCListener.self).listener
    guard let handler else {
        target.serviceRegistrationUpdateHandler = nil
        return
    }
    let block = NWCBlock(handler)
    target.serviceRegistrationUpdateHandler = { change in
        switch change {
        case .add(let endpoint): block.call(endpoint.nwObject, true)
        case .remove(let endpoint): block.call(endpoint.nwObject, false)
        }
    }
}
