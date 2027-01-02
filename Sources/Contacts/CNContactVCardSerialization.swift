import Foundation

/// Reads and writes contacts as vCards. Writes vCard 3.0 (UTF-8, lines folded at 75 bytes); reads 2.1, 3.0 and
/// 4.0 cards, one or many.
open class CNContactVCardSerialization: NSObject, @unchecked Sendable {
    /// The keys `data(with:)` writes.
    open class func descriptorForRequiredKeys() -> any CNKeyDescriptor {
        _CNKeyList([CNContactTypeKey, CNContactNamePrefixKey, CNContactGivenNameKey, CNContactMiddleNameKey, CNContactFamilyNameKey,
                    CNContactNameSuffixKey, CNContactNicknameKey, CNContactPhoneticGivenNameKey, CNContactPhoneticMiddleNameKey,
                    CNContactPhoneticFamilyNameKey, CNContactOrganizationNameKey, CNContactDepartmentNameKey, CNContactJobTitleKey,
                    CNContactNoteKey, CNContactImageDataKey, CNContactPhoneNumbersKey, CNContactEmailAddressesKey,
                    CNContactPostalAddressesKey, CNContactUrlAddressesKey, CNContactRelationsKey, CNContactSocialProfilesKey,
                    CNContactInstantMessageAddressesKey, CNContactBirthdayKey, CNContactDatesKey])
    }

    // MARK: Writing

    open class func data(with contacts: [CNContact]) throws -> Data {
        var out = ""
        for contact in contacts { out += card(contact) }
        return Data(out.utf8)
    }

    private static func escape(_ text: String) -> String {
        var result = ""
        for c in text {
            switch c {
            case "\\": result += "\\\\"
            case ",": result += "\\,"
            case ";": result += "\\;"
            case "\n": result += "\\n"
            case "\r": continue
            default: result.append(c)
            }
        }
        return result
    }

    /// A content line, folded so no line is longer than 75 bytes.
    private static func line(_ text: String) -> String {
        var lines: [String] = [], current = "", size = 0
        for c in text {
            let bytes = String(c).utf8.count
            if size + bytes > 75 {
                lines.append(current)
                current = " "
                size = 1
            }
            current.append(c)
            size += bytes
        }
        lines.append(current)
        return lines.joined(separator: "\r\n") + "\r\n"
    }

    private static let types: [String: String] = [
        CNLabelHome: "HOME", CNLabelWork: "WORK", CNLabelOther: "OTHER", CNLabelPhoneNumberMobile: "CELL", CNLabelPhoneNumberiPhone: "IPHONE",
        CNLabelPhoneNumberMain: "MAIN", CNLabelPhoneNumberHomeFax: "HOME,FAX", CNLabelPhoneNumberWorkFax: "WORK,FAX",
        CNLabelPhoneNumberOtherFax: "OTHER,FAX", CNLabelPhoneNumberPager: "PAGER", CNLabelURLAddressHomePage: "HOMEPAGE",
        CNLabelSchool: "SCHOOL",
    ]

    /// The `type=` parameter for a label, with `extra` first; a custom label goes in `X-ABLabel` instead.
    private static func params(_ label: String?, _ extra: [String] = []) -> (String, String?) {
        var all = extra
        var custom: String?
        if let label, !label.isEmpty {
            if let known = types[label] { all += known.split(separator: ",").map(String.init) } else { custom = label }
        }
        return (all.map { ";type=\($0)" }.joined(), custom)
    }

    private static func date(_ c: DateComponents) -> String? {
        guard let month = c.month, let day = c.day else { return nil }
        let md = (month < 10 ? "0" : "") + "\(month)" + (day < 10 ? "0" : "") + "\(day)"
        guard let year = c.year else { return "--" + md }
        return String(repeating: "0", count: max(0, 4 - String(year).count)) + "\(year)" + md
    }

    private static func card(_ c: CNContact) -> String {
        var out = "BEGIN:VCARD\r\nVERSION:3.0\r\nPRODID:-//AndroidKit//Contacts//EN\r\n"
        out += line("N:" + [c.familyName, c.givenName, c.middleName, c.namePrefix, c.nameSuffix].map(escape).joined(separator: ";"))
        out += line("FN:" + escape(CNContactFormatter.string(from: c, style: .fullName) ?? ""))
        if !c.nickname.isEmpty { out += line("NICKNAME:" + escape(c.nickname)) }
        if !c.phoneticGivenName.isEmpty { out += line("X-PHONETIC-FIRST-NAME:" + escape(c.phoneticGivenName)) }
        if !c.phoneticMiddleName.isEmpty { out += line("X-PHONETIC-MIDDLE-NAME:" + escape(c.phoneticMiddleName)) }
        if !c.phoneticFamilyName.isEmpty { out += line("X-PHONETIC-LAST-NAME:" + escape(c.phoneticFamilyName)) }
        if !c.previousFamilyName.isEmpty { out += line("X-MAIDENNAME:" + escape(c.previousFamilyName)) }
        if !c.organizationName.isEmpty || !c.departmentName.isEmpty {
            out += line("ORG:" + escape(c.organizationName) + ";" + escape(c.departmentName))
        }
        if !c.jobTitle.isEmpty { out += line("TITLE:" + escape(c.jobTitle)) }
        if c.contactType == .organization { out += "X-ABShowAs:COMPANY\r\n" }
        var item = 0
        func add(_ name: String, _ label: String?, _ extra: [String], _ value: String) {
            let (p, custom) = params(label, extra)
            if let custom {
                item += 1
                out += line("item\(item).\(name)\(p):\(value)")
                out += line("item\(item).X-ABLabel:" + escape(custom))
            } else {
                out += line("\(name)\(p):\(value)")
            }
        }
        for e in c.emailAddresses { add("EMAIL", e.label, ["INTERNET"], escape(String(describing: e.value))) }
        for p in c.phoneNumbers { add("TEL", p.label, [], escape(p.value.stringValue)) }
        for a in c.postalAddresses {
            let v = a.value
            add("ADR", a.label, [], ";;" + [v.street, v.city, v.state, v.postalCode, v.country].map(escape).joined(separator: ";"))
        }
        for u in c.urlAddresses { add("URL", u.label, [], escape(String(describing: u.value))) }
        for r in c.contactRelations {
            add("X-ABRELATEDNAMES", r.label.map(CNLabeledValue<CNContactRelation>.localizedString(forLabel:)), [], escape(r.value.name))
        }
        for i in c.instantMessageAddresses {
            add("IMPP", i.label, ["X-SERVICE-TYPE=\(i.value.service)"], escape("x-apple:" + i.value.username))
        }
        for s in c.socialProfiles {
            let v = s.value
            add("X-SOCIALPROFILE", s.label, ["type=\(v.service)", "x-user=\(v.username)"], escape(v.urlString))
        }
        if let birthday = c.birthday.flatMap(date) { out += "BDAY:\(birthday)\r\n" }
        for d in c.dates {
            guard let text = date(_components(d.value)) else { continue }
            add("X-ABDATE", d.label == CNLabelDateAnniversary ? "_$!<Anniversary>!$_" : d.label, [], text)
        }
        if !c.note.isEmpty { out += line("NOTE:" + escape(c.note)) }
        if let image = c.imageData {
            let png = image.starts(with: [0x89, 0x50, 0x4E, 0x47])
            out += line("PHOTO;ENCODING=b;TYPE=\(png ? "PNG" : "JPEG"):" + image.base64EncodedString())
        }
        return out + "END:VCARD\r\n"
    }

    // MARK: Reading

    /// The contacts in the data; `CNError.vCardMalformed` when it holds no vCard or a card isn't closed.
    open class func contacts(with data: Data) throws -> [CNContact] {
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            throw CNError(.vCardMalformed)
        }
        // Unfold: a line that starts with a space or tab continues the one before.
        var lines: [String] = []
        for raw in text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n").split(separator: "\n",
                                                                                                                     omittingEmptySubsequences: false) {
            if let first = raw.first, first == " " || first == "\t", !lines.isEmpty {
                lines[lines.count - 1] += raw.dropFirst()
            } else if lines.last?.hasSuffix("=") == true, lines.last?.uppercased().contains("QUOTED-PRINTABLE") == true {
                lines[lines.count - 1] = String(lines[lines.count - 1].dropLast()) + raw
            } else {
                lines.append(String(raw))
            }
        }
        var result: [CNContact] = []
        var current: [Property]?
        for line in lines where !line.isEmpty {
            guard let property = Property(line) else { continue }
            switch (property.name, property.value.uppercased()) {
            case ("BEGIN", "VCARD"): current = []
            case ("END", "VCARD"):
                guard let properties = current else { throw CNError(.vCardMalformed) }
                result.append(contact(properties))
                current = nil
            default: current?.append(property)
            }
        }
        if current != nil || result.isEmpty { throw CNError(.vCardMalformed) }
        return result
    }

    struct Property {
        var group: String?
        var name: String
        var params: [(String, String)]
        var value: String

        init?(_ line: String) {
            // The name and parameters end at the first colon outside quotes.
            var inQuotes = false
            var colon: String.Index?
            for i in line.indices {
                if line[i] == "\"" { inQuotes.toggle() }
                if line[i] == ":", !inQuotes {
                    colon = i
                    break
                }
            }
            guard let colon else { return nil }
            value = String(line[line.index(after: colon)...])
            var head = line[..<colon].split(separator: ";", omittingEmptySubsequences: false).map(String.init)
            guard !head.isEmpty else { return nil }
            var first = head.removeFirst()
            if let dot = first.firstIndex(of: ".") {
                group = String(first[..<dot])
                first = String(first[first.index(after: dot)...])
            }
            name = first.uppercased()
            params = head.map { p in
                if let eq = p.firstIndex(of: "=") {
                    return (String(p[..<eq]).uppercased(), String(p[p.index(after: eq)...]).trimmingCharacters(in: CharacterSet(charactersIn: "\"")))
                }
                // vCard 2.1 writes types bare: TEL;HOME;VOICE.
                return ("TYPE", p)
            }
        }

        var types: [String] {
            params.filter { $0.0 == "TYPE" }.flatMap { $0.1.split(separator: ",").map { $0.uppercased() } }
        }

        func param(_ name: String) -> String? { params.first { $0.0 == name }?.1 }

        /// The value unescaped, decoded from quoted-printable when it's marked so.
        var text: String { CNContactVCardSerialization.unescape(decoded) }

        var decoded: String {
            guard param("ENCODING")?.uppercased() == "QUOTED-PRINTABLE" else { return value }
            let utf8 = Array(value.utf8)
            var bytes: [UInt8] = []
            var i = 0
            while i < utf8.count {
                if utf8[i] == UInt8(ascii: "="), i + 2 < utf8.count, let hex = UInt8(String(decoding: utf8[(i + 1)...(i + 2)], as: UTF8.self), radix: 16) {
                    bytes.append(hex)
                    i += 3
                } else {
                    bytes.append(utf8[i])
                    i += 1
                }
            }
            return String(decoding: bytes, as: UTF8.self)
        }

        /// The structured value's components, split at unescaped semicolons.
        var components: [String] {
            var parts: [String] = [], current = "", escaped = false
            for c in decoded {
                if escaped {
                    current.append("\\")
                    current.append(c)
                    escaped = false
                } else if c == "\\" {
                    escaped = true
                } else if c == ";" {
                    parts.append(CNContactVCardSerialization.unescape(current))
                    current = ""
                } else {
                    current.append(c)
                }
            }
            parts.append(CNContactVCardSerialization.unescape(current))
            return parts
        }
    }

    static func unescape(_ text: String) -> String {
        var result = "", escaped = false
        for c in text {
            if escaped {
                result.append(c == "n" || c == "N" ? "\n" : c)
                escaped = false
            } else if c == "\\" {
                escaped = true
            } else {
                result.append(c)
            }
        }
        return result
    }

    private static func label(_ types: [String], custom: String?) -> String? {
        if let custom { return custom == "_$!<Anniversary>!$_" ? CNLabelDateAnniversary : CNContact._relationLabel(custom).flatMap { $0 } }
        let t = Set(types)
        if t.contains("FAX") { return t.contains("HOME") ? CNLabelPhoneNumberHomeFax : t.contains("WORK") ? CNLabelPhoneNumberWorkFax : CNLabelPhoneNumberOtherFax }
        if t.contains("IPHONE") { return CNLabelPhoneNumberiPhone }
        if t.contains("CELL") { return CNLabelPhoneNumberMobile }
        if t.contains("MAIN") { return CNLabelPhoneNumberMain }
        if t.contains("PAGER") { return CNLabelPhoneNumberPager }
        if t.contains("HOMEPAGE") { return CNLabelURLAddressHomePage }
        if t.contains("HOME") { return CNLabelHome }
        if t.contains("WORK") { return CNLabelWork }
        if t.contains("SCHOOL") { return CNLabelSchool }
        if t.contains("OTHER") { return CNLabelOther }
        return nil
    }

    private static func dateComponents(_ text: String) -> DateComponents? {
        let digits = text.prefix { $0 != "T" }.replacingOccurrences(of: "-", with: "")
        var c = DateComponents()
        c.calendar = Calendar(identifier: .gregorian)
        if text.hasPrefix("--"), digits.count >= 4 {
            c.month = Int(digits.prefix(2))
            c.day = Int(digits.dropFirst(2).prefix(2))
        } else if digits.count >= 8 {
            c.year = Int(digits.prefix(4))
            c.month = Int(digits.dropFirst(4).prefix(2))
            c.day = Int(digits.dropFirst(6).prefix(2))
        } else {
            return nil
        }
        return c.month == nil || c.day == nil ? nil : c
    }

    private static func contact(_ properties: [Property]) -> CNContact {
        let c = CNMutableContact()
        var customLabels: [String: String] = [:]
        for p in properties where p.name == "X-ABLABEL" { if let group = p.group { customLabels[group] = p.text } }
        func labelOf(_ p: Property) -> String? { label(p.types, custom: p.group.flatMap { customLabels[$0] }) }
        var showAsCompany = false
        for p in properties {
            switch p.name {
            case "N":
                let n = p.components + Array(repeating: "", count: 5)
                c.familyName = n[0]
                c.givenName = n[1]
                c.middleName = n[2]
                c.namePrefix = n[3]
                c.nameSuffix = n[4]
            case "FN":
                if c.givenName.isEmpty, c.familyName.isEmpty, properties.first(where: { $0.name == "N" }) == nil { c.givenName = p.text }
            case "NICKNAME": c.nickname = p.text
            case "X-PHONETIC-FIRST-NAME": c.phoneticGivenName = p.text
            case "X-PHONETIC-MIDDLE-NAME": c.phoneticMiddleName = p.text
            case "X-PHONETIC-LAST-NAME": c.phoneticFamilyName = p.text
            case "X-MAIDENNAME": c.previousFamilyName = p.text
            case "ORG":
                let org = p.components
                c.organizationName = org.first ?? ""
                c.departmentName = org.count > 1 ? org[1] : ""
            case "TITLE": c.jobTitle = p.text
            case "NOTE": c.note = p.text
            case "X-ABSHOWAS": showAsCompany = p.text.uppercased() == "COMPANY"
            case "TEL": c.phoneNumbers.append(CNLabeledValue(label: labelOf(p), value: CNPhoneNumber(stringValue: p.text)))
            case "EMAIL": c.emailAddresses.append(CNLabeledValue(label: labelOf(p), value: NSString(string: p.text)))
            case "URL": c.urlAddresses.append(CNLabeledValue(label: labelOf(p), value: NSString(string: p.text)))
            case "ADR":
                let a = p.components + Array(repeating: "", count: 7)
                let address = CNMutablePostalAddress()
                address.street = [a[1], a[2]].filter { !$0.isEmpty }.joined(separator: "\n")
                address.city = a[3]
                address.state = a[4]
                address.postalCode = a[5]
                address.country = a[6]
                c.postalAddresses.append(CNLabeledValue(label: labelOf(p), value: address))
            case "X-ABRELATEDNAMES":
                c.contactRelations.append(CNLabeledValue(label: labelOf(p), value: CNContactRelation(name: p.text)))
            case "IMPP":
                var username = p.text
                if let colon = username.firstIndex(of: ":") { username = String(username[username.index(after: colon)...]) }
                let service = p.param("X-SERVICE-TYPE") ?? String(p.text.prefix { $0 != ":" })
                c.instantMessageAddresses.append(CNLabeledValue(label: labelOf(p), value: CNInstantMessageAddress(username: username, service: service)))
            case "X-SOCIALPROFILE":
                let service = p.params.first { $0.0 == "TYPE" }?.1 ?? ""
                c.socialProfiles.append(CNLabeledValue(label: nil, value: CNSocialProfile(urlString: p.text, username: p.param("X-USER"),
                                                                                          userIdentifier: p.param("X-USERID"), service: service)))
            case "BDAY": c.birthday = dateComponents(p.text)
            case "X-ABDATE", "ANNIVERSARY":
                if let date = dateComponents(p.text) {
                    c.dates.append(CNLabeledValue(label: p.name == "ANNIVERSARY" ? CNLabelDateAnniversary : labelOf(p), value: _nsComponents(date)))
                }
            case "PHOTO":
                var value = p.value
                if value.hasPrefix("data:"), let comma = value.firstIndex(of: ",") { value = String(value[value.index(after: comma)...]) }
                if let data = Data(base64Encoded: value.filter { !$0.isWhitespace }) { c.imageData = data }
            default: break
            }
        }
        if showAsCompany { c.contactType = .organization }
        return CNContact(copying: c)
    }
}
