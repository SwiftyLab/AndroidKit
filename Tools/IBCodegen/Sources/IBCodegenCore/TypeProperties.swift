import Foundation

extension DocumentGenerator {
    /// The properties of each kind of view.
    func typeProperties(_ n: IBNode, _ v: String, _ b: FunctionBody) {
        let id = n.attributes["id"]
        func set(_ attr: String, _ prop: String? = nil, number: Bool = false, enumCase: Bool = false, map: [String: String]? = nil) {
            guard let s = n.attr(attr) else { return }
            let p = prop ?? attr
            if number { b.emit("\(v).\(p) = \(SwiftValue.number(s))") }
            else if enumCase { b.emit("\(v).\(p) = .\(map?[s] ?? s)") }
            else { b.emit("\(v).\(p) = \(SwiftValue.string(s))") }
        }
        func flag(_ attr: String, _ prop: String) {
            if let s = n.bool(attr) { b.emit("\(v).\(prop) = \(s)") }
        }
        func colors(_ keys: [String: String]) {
            for c in n.children where c.name == "color" {
                if let k = c.key, let p = keys[k] { b.emit("\(v).\(p) = \(color(c))") }
            }
            for c in n.children where c.name == "nil" {
                if let k = c.key, let p = keys[k] {
                    c.handled = true
                    if k != "highlightedColor" { b.emit("\(v).\(p) = nil") }
                }
            }
        }
        func fontChild(_ prop: String) {
            if let f = n.child(named: "fontDescription", key: "fontDescription") { b.emit("\(v).\(prop) = \(font(f))") }
            if let f = n.child(named: "font", key: "font") {
                f.handled = true
                b.emit("\(v).\(prop) = \(legacyFont(f))")
            }
        }
        func textChild(_ prop: String, _ property: String) {
            if let s = n.attr(prop) { b.emit("\(v).\(prop) = \(text(s, id: id, property: property))") }
            if let c = n.children.first(where: { ($0.name == "string" || $0.name == "mutableString") && $0.key == prop }) {
                c.handled = true
                b.emit("\(v).\(prop) = \(text(c.text, id: id, property: property))")
            }
        }
        func controlProperties() {
            set("contentHorizontalAlignment", enumCase: true)
            set("contentVerticalAlignment", enumCase: true)
            flag("enabled", "isEnabled")
            flag("selected", "isSelected")
            flag("highlighted", "isHighlighted")
        }
        func scrollProperties() {
            for (attr, prop) in [("showsHorizontalScrollIndicator", "showsHorizontalScrollIndicator"),
                                 ("showsVerticalScrollIndicator", "showsVerticalScrollIndicator"), ("bounces", "bounces"),
                                 ("alwaysBounceVertical", "alwaysBounceVertical"), ("alwaysBounceHorizontal", "alwaysBounceHorizontal"),
                                 ("pagingEnabled", "isPagingEnabled"), ("scrollEnabled", "isScrollEnabled"),
                                 ("directionalLockEnabled", "isDirectionalLockEnabled"), ("bouncesZoom", "bouncesZoom"),
                                 ("delaysContentTouches", "delaysContentTouches"), ("canCancelContentTouches", "canCancelContentTouches"),
                                 ("scrollsToTop", "scrollsToTop"), ("automaticallyAdjustsScrollIndicatorInsets", "automaticallyAdjustsScrollIndicatorInsets")] {
                flag(attr, prop)
            }
            set("keyboardDismissMode", enumCase: true)
            set("contentInsetAdjustmentBehavior", enumCase: true)
            set("indicatorStyle", enumCase: true)
            set("minimumZoomScale", number: true)
            set("maximumZoomScale", number: true)
            for c in n.children where c.name == "inset" {
                switch c.key {
                case "contentInset"?: b.emit("\(v).contentInset = \(insets(c))")
                case "scrollIndicatorInsets"?: b.emit("\(v).scrollIndicatorInsets = \(insets(c))")
                default: break
                }
            }
        }
        /// `decodesCapitalization`: a text field or view decoded from a document doesn't capitalize unless its
        /// traits say so (iOS's decoder starts it at `.none`, where one made in code starts at `.sentences`).
        func inputTraits(decodesCapitalization: Bool = false) {
            let t = n.child(named: "textInputTraits")
            if decodesCapitalization, t?.attributes["autocapitalizationType"] == nil {
                b.emit("\(v).autocapitalizationType = .none")
            }
            guard let t else { return }
            t.handled = true
            let enums: [(String, String, [String: String]?)] = [
                ("autocapitalizationType", "autocapitalizationType", nil), ("autocorrectionType", "autocorrectionType", nil),
                ("spellCheckingType", "spellCheckingType", nil), ("keyboardType", "keyboardType", nil),
                ("keyboardAppearance", "keyboardAppearance", ["alert": "dark"]), ("returnKeyType", "returnKeyType", ["default": "default"]),
                ("smartDashesType", "smartDashesType", nil), ("smartQuotesType", "smartQuotesType", nil),
                ("smartInsertDeleteType", "smartInsertDeleteType", nil),
            ]
            for (attr, prop, map) in enums {
                if let s = t.attr(attr) { b.emit("\(v).\(prop) = .\(map?[s] ?? s)") }
            }
            if let s = t.bool("secureTextEntry") { b.emit("\(v).isSecureTextEntry = \(s)") }
            if let s = t.bool("enablesReturnKeyAutomatically") { b.emit("\(v).enablesReturnKeyAutomatically = \(s)") }
            if let s = t.attr("textContentType") {
                b.emit("\(v).textContentType = .\(SwiftValue.textContentTypes[s] ?? s)")
            }
        }

        switch n.name {
        case "label":
            textChild("text", "text")
            set("textAlignment", enumCase: true)
            set("lineBreakMode", enumCase: true, map: SwiftValue.lineBreakModes)
            set("numberOfLines", number: true)
            set("baselineAdjustment", enumCase: true)
            flag("adjustsFontSizeToFit", "adjustsFontSizeToFitWidth")
            flag("adjustsFontForContentSizeCategory", "adjustsFontForContentSizeCategory")
            flag("enabled", "isEnabled")
            flag("highlighted", "isHighlighted")
            set("minimumScaleFactor", number: true)
            set("preferredMaxLayoutWidth", number: true)
            if let s = n.attr("minimumFontSize"), n.attributes["minimumScaleFactor"] == nil, let size = Double(s), size > 0 {
                // The deprecated minimum font size becomes the scale factor iOS derives from it.
                let base = n.child(named: "fontDescription")?.attributes["pointSize"].flatMap(Double.init) ?? 17
                b.emit("\(v).minimumScaleFactor = \(min(1, size / base))")
            }
            fontChild("font")
            colors(["textColor": "textColor", "highlightedColor": "highlightedTextColor", "shadowColor": "shadowColor"])
            if let s = n.child(named: "size", key: "shadowOffset") { b.emit("\(v).shadowOffset = \(size(s))") }
            if let a = n.child(named: "attributedString", key: "attributedText") { b.emit("\(v).attributedText = \(attributedString(a))") }

        case "button":
            controlProperties()
            set("lineBreakMode", "titleLabel?.lineBreakMode", enumCase: true, map: SwiftValue.lineBreakModes)
            flag("adjustsImageWhenHighlighted", "adjustsImageWhenHighlighted")
            flag("adjustsImageWhenDisabled", "adjustsImageWhenDisabled")
            flag("showsTouchWhenHighlighted", "showsTouchWhenHighlighted")
            flag("reversesTitleShadowWhenHighlighted", "reversesTitleShadowWhenHighlighted")
            flag("showsMenuAsPrimaryAction", "showsMenuAsPrimaryAction")
            flag("changesSelectionAsPrimaryAction", "changesSelectionAsPrimaryAction")
            flag("pointerInteraction", "isPointerInteractionEnabled")
            set("role", enumCase: true)
            n.ignore("buttonType")
            if let f = n.child(named: "fontDescription", key: "fontDescription") { b.emit("\(v).titleLabel?.font = \(font(f))") }
            for c in n.children where c.name == "inset" {
                switch c.key {
                case "imageEdgeInsets"?, "contentEdgeInsets"?, "titleEdgeInsets"?:
                    b.emit("\(v).\(c.key!) = \(insets(c))")
                default: break
                }
            }
            // A button with a configuration shows the configuration's title: as when iOS decodes the nib, the
            // states' titles (Interface Builder's placeholder "Button" among them) aren't set.
            let configured = n.child(named: "buttonConfiguration") != nil
            for state in n.children(named: "state") { buttonState(state, v, b, titles: !configured) }
            if let config = n.child(named: "buttonConfiguration") { buttonConfiguration(config, v, b) }
            colors(["tintColor": "tintColor"])
            if let p = n.child(named: "preferredSymbolConfiguration") {
                p.handled = true
                p.consumed.formUnion(p.attributes.keys)
            }

        case "imageView":
            let system = n.attr("catalog") == "system"
            if let s = n.attr("image") { b.emit("\(v).image = \(image(s, system: system))") }
            if let s = n.attr("highlightedImage") { b.emit("\(v).highlightedImage = \(image(s))") }
            for c in n.children(named: "imageReference") {
                b.emit("\(v).\(c.key == "highlightedImage" ? "highlightedImage" : "image") = \(imageReference(c))")
            }
            flag("highlighted", "isHighlighted")
            flag("adjustsImageSizeForAccessibilityContentSizeCategory", "adjustsImageSizeForAccessibilityContentSizeCategory")
            if let p = n.child(named: "preferredSymbolConfiguration") {
                p.handled = true
                p.consumed.formUnion(p.attributes.keys)
            }

        case "stackView":
            set("axis", enumCase: true)
            set("alignment", enumCase: true)
            set("distribution", enumCase: true)
            set("spacing", number: true)
            flag("baselineRelativeArrangement", "isBaselineRelativeArrangement")
            // iOS arranges a stack view's subviews inside its margins when the document gives it margins, and
            // never otherwise: the decoder goes by the margins, not by this attribute.
            n.ignore("layoutMarginsRelativeArrangement")
            if n.child(named: "edgeInsets", key: "layoutMargins") != nil || n.child(named: "directionalEdgeInsets", key: "directionalLayoutMargins") != nil {
                b.emit("\(v).isLayoutMarginsRelativeArrangement = true")
            }

        case "scrollView":
            scrollProperties()

        case "textField":
            controlProperties()
            textChild("text", "text")
            textChild("placeholder", "placeholder")
            set("borderStyle", enumCase: true)
            set("textAlignment", enumCase: true)
            set("clearButtonMode", enumCase: true)
            set("minimumFontSize", number: true)
            flag("clearsOnBeginEditing", "clearsOnBeginEditing")
            flag("adjustsFontSizeToFit", "adjustsFontSizeToFitWidth")
            flag("adjustsFontForContentSizeCategory", "adjustsFontForContentSizeCategory")
            fontChild("font")
            colors(["textColor": "textColor"])
            if let s = n.attr("background") { b.emit("\(v).background = \(image(s))") }
            inputTraits(decodesCapitalization: true)

        case "textView":
            scrollProperties()
            textChild("text", "text")
            set("textAlignment", enumCase: true)
            flag("editable", "isEditable")
            flag("selectable", "isSelectable")
            flag("adjustsFontForContentSizeCategory", "adjustsFontForContentSizeCategory")
            fontChild("font")
            colors(["textColor": "textColor"])
            inputTraits(decodesCapitalization: true)
            if let d = n.child(named: "dataDetectorType") {
                d.handled = true
                let map = ["phoneNumber": "phoneNumber", "link": "link", "address": "address", "calendarEvent": "calendarEvent",
                           "shipmentTrackingNumber": "shipmentTrackingNumber", "flightNumber": "flightNumber", "lookupSuggestion": "lookupSuggestion"]
                let types = d.attributes.keys.sorted().compactMap { k -> String? in
                    guard k != "key", d.bool(k) == true, let t = map[k] else { return nil }
                    return "." + t
                }
                d.consumed.insert("key")
                b.emit("\(v).dataDetectorTypes = [\(types.joined(separator: ", "))]")
            }
            if let a = n.child(named: "attributedString", key: "attributedText") { b.emit("\(v).attributedText = \(attributedString(a))") }
            for c in n.children where c.name == "inset" && c.key == "textContainerInset" { b.emit("\(v).textContainerInset = \(insets(c))") }

        case "switch":
            controlProperties()
            flag("on", "isOn")
            set("title")
            set("preferredStyle", enumCase: true)
            colors(["onTintColor": "onTintColor", "thumbTintColor": "thumbTintColor"])

        case "segmentedControl":
            controlProperties()
            n.ignore("segmentControlStyle")
            flag("momentary", "isMomentary")
            flag("apportionsSegmentWidthsByContent", "apportionsSegmentWidthsByContent")
            if let segments = n.child(named: "segments") {
                segments.handled = true
                b.emit("\(v).removeAllSegments()")
                for (i, s) in segments.children(named: "segment").enumerated() {
                    s.handled = true
                    if let img = s.attr("image") {
                        b.emit("\(v).insertSegment(with: \(image(img)), at: \(i), animated: false)")
                    } else {
                        let title = s.attr("title") ?? ""
                        b.emit("\(v).insertSegment(withTitle: \(text(title, id: id, property: "segmentTitles[\(i)]")), at: \(i), animated: false)")
                    }
                    if s.bool("enabled") == false { b.emit("\(v).setEnabled(false, forSegmentAt: \(i))") }
                    if let w = s.attr("width") { b.emit("\(v).setWidth(\(SwiftValue.number(w)), forSegmentAt: \(i))") }
                }
            }
            set("selectedSegmentIndex", number: true)
            colors(["selectedSegmentTintColor": "selectedSegmentTintColor"])

        case "slider":
            controlProperties()
            set("value", number: true)
            set("minValue", "minimumValue", number: true)
            set("maxValue", "maximumValue", number: true)
            flag("continuous", "isContinuous")
            colors(["minimumTrackTintColor": "minimumTrackTintColor", "maximumTrackTintColor": "maximumTrackTintColor", "thumbTintColor": "thumbTintColor"])

        case "stepper":
            controlProperties()
            set("value", number: true)
            set("minimumValue", number: true)
            set("maximumValue", number: true)
            set("stepValue", number: true)
            flag("continuous", "isContinuous")
            flag("autorepeat", "autorepeat")
            flag("wraps", "wraps")

        case "pageControl":
            controlProperties()
            set("numberOfPages", number: true)
            set("currentPage", number: true)
            flag("hidesForSinglePage", "hidesForSinglePage")
            set("backgroundStyle", enumCase: true)
            colors(["pageIndicatorTintColor": "pageIndicatorTintColor", "currentPageIndicatorTintColor": "currentPageIndicatorTintColor"])

        case "activityIndicatorView":
            n.ignore("style")
            flag("hidesWhenStopped", "hidesWhenStopped")
            colors(["color": "color"])
            if n.bool("animating") == true { b.late.append("\(v).startAnimating()") }

        case "progressView":
            set("progress", number: true)
            set("progressViewStyle", enumCase: true)
            colors(["progressTintColor": "progressTintColor", "trackTintColor": "trackTintColor"])

        case "datePicker":
            controlProperties()
            set("datePickerMode", enumCase: true)
            set("style", "preferredDatePickerStyle", enumCase: true)
            set("minuteInterval", number: true)
            if let d = n.child(named: "date", key: "date") { d.handled = true }

        case "tableView":
            scrollProperties()
            n.ignore("style", "dataMode")
            set("separatorStyle", enumCase: true, map: SwiftValue.separatorStyles)
            set("rowHeight", number: true)
            set("estimatedRowHeight", number: true)
            set("sectionHeaderHeight", number: true)
            set("sectionFooterHeight", number: true)
            set("estimatedSectionHeaderHeight", number: true)
            set("estimatedSectionFooterHeight", number: true)
            set("sectionIndexMinimumDisplayRowCount", number: true)
            flag("allowsSelection", "allowsSelection")
            flag("allowsMultipleSelection", "allowsMultipleSelection")
            flag("allowsSelectionDuringEditing", "allowsSelectionDuringEditing")
            flag("allowsMultipleSelectionDuringEditing", "allowsMultipleSelectionDuringEditing")
            set("separatorInsetReference", enumCase: true)
            colors(["separatorColor": "separatorColor", "sectionIndexColor": "sectionIndexColor",
                    "sectionIndexBackgroundColor": "sectionIndexBackgroundColor", "sectionIndexTrackingBackgroundColor": "sectionIndexTrackingBackgroundColor"])
            for c in n.children where c.name == "inset" && c.key == "separatorInset" { b.emit("\(v).separatorInset = \(insets(c))") }
            if let prototypes = n.child(named: "prototypes") {
                prototypes.handled = true
                for cell in prototypes.children(named: "tableViewCell") { prototype(cell, table: v, b) }
            }
            if n.child(named: "sections") != nil { warn("static table view cells aren't supported; the table starts empty") }

        case "collectionView":
            scrollProperties()
            n.ignore("dataMode")
            flag("prefetchingEnabled", "isPrefetchingEnabled")
            flag("allowsSelection", "allowsSelection")
            flag("allowsMultipleSelection", "allowsMultipleSelection")
            if let cells = n.child(named: "cells") {
                cells.handled = true
                for cell in cells.children(named: "collectionViewCell") { prototype(cell, table: v, b) }
            }
            for c in n.children where c.name == "collectionReusableView" {
                if c.key == "sectionHeaderView" || c.key == "sectionFooterView" { prototype(c, table: v, b) }
            }

        case "tableViewCell":
            n.ignore("style", "reuseIdentifier", "rowHeight", "textLabel", "detailTextLabel", "imageView")
            set("selectionStyle", enumCase: true)
            set("accessoryType", enumCase: true)
            set("editingAccessoryType", enumCase: true)
            set("indentationWidth", number: true)
            set("indentationLevel", number: true)
            set("focusStyle", enumCase: true)
            flag("shouldIndentWhileEditing", "shouldIndentWhileEditing")
            flag("showsReorderControl", "showsReorderControl")
            for c in n.children where c.name == "inset" && c.key == "separatorInset" { b.emit("\(v).separatorInset = \(insets(c))") }

        case "collectionViewCell", "collectionReusableView":
            n.ignore("reuseIdentifier")

        case "visualEffectView":
            if let e = n.child(named: "blurEffect") {
                e.handled = true
                b.emit("\(v).effect = UIBlurEffect(style: .\(e.attr("style") ?? "regular"))")
            } else if let e = n.child(named: "vibrancyEffect") {
                e.handled = true
                let blur = e.child(named: "blurEffect")
                blur?.handled = true
                let style = e.attr("style").map { ", style: .\($0)" } ?? ""
                b.emit("\(v).effect = UIVibrancyEffect(blurEffect: UIBlurEffect(style: .\(blur?.attr("style") ?? "regular"))\(style))")
            }

        case "navigationBar", "toolbar", "tabBar":
            set("barStyle", enumCase: true)
            flag("translucent", "isTranslucent")
            flag("prefersLargeTitles", "prefersLargeTitles")
            colors(["barTintColor": "barTintColor"])
            if let items = n.child(named: "items") {
                items.handled = true
                let made = items.children.compactMap { buildObject($0, b) }
                if !made.isEmpty { b.emit("\(v).items = [\(made.joined(separator: ", "))]") }
            }
            for c in n.children where c.name == "textAttributes" || c.name == "navigationBarAppearance" || c.name == "toolbarAppearance" {
                warn("<\(c.name)> isn't supported")
            }

        case "searchBar":
            textChild("text", "text")
            textChild("placeholder", "placeholder")
            textChild("prompt", "prompt")
            set("searchBarStyle", enumCase: true)
            set("barStyle", enumCase: true)
            flag("showsCancelButton", "showsCancelButton")
            flag("showsBookmarkButton", "showsBookmarkButton")
            flag("translucent", "isTranslucent")
            colors(["barTintColor": "barTintColor"])
            inputTraits()

        case "pickerView":
            flag("showsSelectionIndicator", "showsSelectionIndicator")

        case "mapView":
            set("mapType", enumCase: true)
            for (attr, prop) in [("showsUserLocation", "showsUserLocation"), ("showsBuildings", "showsBuildings"),
                                 ("showsCompass", "showsCompass"), ("showsPointsOfInterest", "showsPointsOfInterest"),
                                 ("showsScale", "showsScale"), ("showsTraffic", "showsTraffic"),
                                 ("zoomEnabled", "isZoomEnabled"), ("scrollEnabled", "isScrollEnabled"),
                                 ("rotateEnabled", "isRotateEnabled"), ("pitchEnabled", "isPitchEnabled")] {
                flag(attr, prop)
            }

        default:
            break
        }
    }

    // MARK: Buttons

    func buttonState(_ s: IBNode, _ v: String, _ b: FunctionBody, titles: Bool = true) {
        s.handled = true
        guard let key = s.key else { return }
        let state = key == "normal" ? ".normal" : "." + key
        if !titles {
            s.ignore("title")
            for c in s.children where c.name == "attributedString" && c.key == "attributedTitle" {
                for n in [c] + c.descendants { n.handled = true; n.consumed.formUnion(n.attributes.keys) }
            }
        }
        if titles, let t = s.attr("title") {
            b.emit("\(v).setTitle(\(text(t, id: s.parent?.attributes["id"], property: "\(key)Title")), for: \(state))")
        }
        let system = s.attr("catalog") == "system"
        if let i = s.attr("image") { b.emit("\(v).setImage(\(image(i, system: system)), for: \(state))") }
        if let i = s.attr("backgroundImage") { b.emit("\(v).setBackgroundImage(\(image(i)), for: \(state))") }
        for c in s.children {
            switch (c.name, c.key) {
            case ("color", "titleColor"?): b.emit("\(v).setTitleColor(\(color(c)), for: \(state))")
            case ("color", "titleShadowColor"?): b.emit("\(v).setTitleShadowColor(\(color(c)), for: \(state))")
            case ("imageReference", "image"?): b.emit("\(v).setImage(\(imageReference(c)), for: \(state))")
            case ("imageReference", "backgroundImage"?): b.emit("\(v).setBackgroundImage(\(imageReference(c)), for: \(state))")
            case ("attributedString", "attributedTitle"?) where titles:
                b.emit("\(v).setAttributedTitle(\(attributedString(c)), for: \(state))")
            case ("preferredSymbolConfiguration", _):
                c.handled = true
                c.consumed.formUnion(c.attributes.keys)
            default: break
            }
        }
    }

    func buttonConfiguration(_ c: IBNode, _ v: String, _ b: FunctionBody) {
        c.handled = true
        let style = c.attr("style") ?? "plain"
        let known: Set<String> = ["plain", "tinted", "gray", "filled", "borderless", "bordered", "borderedTinted", "borderedProminent"]
        let cv = SwiftValue.identifier(c.parent?.attributes["id"] ?? nextAnonymous(), prefix: "config_")
        b.emit("var \(cv) = UIButton.Configuration.\(known.contains(style) ? style : "plain")()")
        let id = c.parent?.attributes["id"]
        if let t = c.attr("title") { b.emit("\(cv).title = \(text(t, id: id, property: "configuration.title"))") }
        if let t = c.attr("subtitle") { b.emit("\(cv).subtitle = \(text(t, id: id, property: "configuration.subtitle"))") }
        if let i = c.attr("image") { b.emit("\(cv).image = \(image(i))") }
        if let s = c.attr("imagePlacement") { b.emit("\(cv).imagePlacement = .\(s)") }
        if let s = c.attr("imagePadding") { b.emit("\(cv).imagePadding = \(SwiftValue.number(s))") }
        if let s = c.attr("titlePadding") { b.emit("\(cv).titlePadding = \(SwiftValue.number(s))") }
        if let s = c.attr("cornerStyle") { b.emit("\(cv).cornerStyle = .\(s)") }
        if let s = c.attr("buttonSize") { b.emit("\(cv).buttonSize = .\(s)") }
        if let s = c.attr("titleAlignment") { b.emit("\(cv).titleAlignment = .\(s)") }
        if let s = c.bool("showsActivityIndicator") { b.emit("\(cv).showsActivityIndicator = \(s)") }
        for d in c.children {
            switch (d.name, d.key) {
            case ("color", "baseForegroundColor"?), ("color", "baseBackgroundColor"?):
                b.emit("\(cv).\(d.key!) = \(color(d))")
            case ("directionalEdgeInsets", "contentInsets"?):
                b.emit("\(cv).contentInsets = \(directionalInsets(d))")
            case ("imageReference", "image"?):
                b.emit("\(cv).image = \(imageReference(d))")
            case ("fontDescription", "titleFontDescription"?):
                let f = font(d)
                b.emit("\(cv).titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in")
                b.emit("    var outgoing = incoming")
                b.emit("    outgoing.font = \(f)")
                b.emit("    return outgoing")
                b.emit("}")
            case ("backgroundConfiguration", _):
                d.handled = true
                d.consumed.formUnion(d.attributes.keys.filter { $0 == "key" })
                if let r = d.attr("cornerRadius") { b.emit("\(cv).background.cornerRadius = \(SwiftValue.number(r))") }
                for e in d.children where e.name == "color" && e.key == "backgroundColor" {
                    b.emit("\(cv).background.backgroundColor = \(color(e))")
                }
            case ("preferredSymbolConfiguration", _):
                d.handled = true
                d.consumed.formUnion(d.attributes.keys)
            default: break
            }
        }
        b.emit("\(v).configuration = \(cv)")
    }

    // MARK: Text

    /// An `<attributedString>`: its fragments with their font, color and paragraph alignment.
    func attributedString(_ a: IBNode) -> String {
        a.handled = true
        var parts: [String] = []
        for f in a.children(named: "fragment") {
            f.handled = true
            var content = f.attr("content") ?? ""
            if let s = f.child(named: "string", key: "content") { s.handled = true; content = s.text }
            var attrs: [String] = []
            if let list = f.child(named: "attributes") {
                list.handled = true
                for at in list.children {
                    switch (at.name, at.key) {
                    case ("color", "NSColor"?): attrs.append(".foregroundColor: \(color(at))")
                    case ("color", "NSBackgroundColor"?): attrs.append(".backgroundColor: \(color(at))")
                    case ("font", "NSFont"?):
                        at.handled = true
                        attrs.append(".font: \(legacyFont(at))")
                    case ("fontDescription", _): attrs.append(".font: \(font(at))")
                    case ("paragraphStyle", "NSParagraphStyle"?):
                        at.handled = true
                        let style = "IBRuntime.paragraphStyle(alignment: \(at.attr("alignment").map { "." + $0 } ?? "nil"), lineBreakMode: \(at.attr("lineBreakMode").flatMap { SwiftValue.lineBreakModes[$0] }.map { "." + $0 } ?? "nil"), lineSpacing: \(at.attr("lineSpacing").map(SwiftValue.number) ?? "nil"), lineHeightMultiple: \(at.attr("lineHeightMultiple").map(SwiftValue.number) ?? "nil"), minimumLineHeight: \(at.attr("minimumLineHeight").map(SwiftValue.number) ?? "nil"), maximumLineHeight: \(at.attr("maximumLineHeight").map(SwiftValue.number) ?? "nil"))"
                        at.ignore("tighteningFactorForTruncation", "allowsDefaultTighteningForTruncation", "baseWritingDirection")
                        for t in at.descendants { t.handled = true; t.consumed.formUnion(t.attributes.keys) }
                        attrs.append(".paragraphStyle: \(style)")
                    case ("integer", "NSUnderline"?):
                        at.handled = true
                        attrs.append(".underlineStyle: \(SwiftValue.number(at.attr("value")))")
                    case ("real", "NSKern"?):
                        at.handled = true
                        attrs.append(".kern: \(SwiftValue.number(at.attr("value")))")
                    default:
                        warn("the text attribute \(at.key ?? at.name) isn't supported")
                    }
                }
            }
            parts.append("(\(SwiftValue.string(content)), [\(attrs.isEmpty ? ":" : attrs.joined(separator: ", "))])")
        }
        return "IBRuntime.attributedString([\(parts.joined(separator: ", "))])"
    }

    /// `<font key="NSFont" size="14" name=".SFNS-Regular"/>`, the font form attributed strings save.
    func legacyFont(_ f: IBNode) -> String {
        f.handled = true
        let size = SwiftValue.number(f.attr("size") ?? "17")
        f.ignore("metaFont")
        if let name = f.attr("name"), !name.hasPrefix(".") {
            return "(UIFont(name: \(SwiftValue.string(name)), size: \(size)) ?? UIFont.systemFont(ofSize: \(size)))"
        }
        if let name = f.attributes["name"], name.contains("Bold") || name.contains("Semibold") {
            return "UIFont.systemFont(ofSize: \(size), weight: .\(name.contains("Semibold") ? "semibold" : "bold"))"
        }
        return "UIFont.systemFont(ofSize: \(size))"
    }
}
