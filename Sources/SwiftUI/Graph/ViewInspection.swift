// Reading descriptions of views without showing them: the buttons in an alert's actions, a tab item's title and
// image.
import UIKit

@MainActor enum ViewInspection {
    /// The views `view` is made of, with tuples, groups, `ForEach`, optionals and conditionals opened.
    static func flatten(_ view: any View) -> [any View] {
        if let tuple = view as? any _TupleViewProtocol { return tuple.childViews.flatMap(flatten) }
        if let forEach = view as? any _ForEachProtocol { return forEach.anyElements().flatMap { flatten($0.view) } }
        if let optional = view as? any _OptionalViewProtocol { return optional.wrappedView.map(flatten) ?? [] }
        if let conditional = view as? any _ConditionalProtocol { return flatten(conditional.branch.view) }
        if view is EmptyView { return [] }
        if let part = view as? any _ConfigurationPart { return flatten(part.view) }
        if let group = view as? any _ContentProviding, !(view is any _ModifiedContentProtocol) { return flatten(group.anyContent) }
        return [view]
    }

    /// `view` without its modifiers.
    static func unmodified(_ view: any View) -> any View {
        var view = view
        while let modified = view as? any _AnyModifiedContent, let content = modified._anyContent as? any View { view = content }
        return view
    }

    /// The first text in `view`, as a plain string.
    static func text(in view: any View, environment: EnvironmentValues = EnvironmentValues()) -> String? {
        for view in flatten(unmodified(view)) {
            let view = unmodified(view)
            if let text = view as? Text { return text.plainString(in: environment) }
            if let label = view as? any _LabelProtocol, let title = text(in: label.anyTitle, environment: environment) { return title }
            if let button = view as? any _ButtonProtocol, let title = text(in: button.anyLabel, environment: environment) { return title }
            if let content = view as? any _ContentProviding, let title = text(in: content.anyContent, environment: environment) { return title }
            if let tuple = view as? any _TupleViewProtocol {
                for child in tuple.childViews { if let title = text(in: child, environment: environment) { return title } }
            }
        }
        return nil
    }

    /// The first image in `view`.
    static func image(in view: any View, environment: EnvironmentValues = EnvironmentValues()) -> UIImage? {
        for view in flatten(unmodified(view)) {
            let view = unmodified(view)
            if let image = view as? Image { return image.uiImage(in: environment) }
            if let label = view as? any _LabelProtocol, let image = image(in: label.anyIcon, environment: environment) { return image }
            if let content = view as? any _ContentProviding, let image = image(in: content.anyContent, environment: environment) { return image }
        }
        return nil
    }

    /// The buttons in `view`: title, role, action.
    static func buttons(in view: any View, environment: EnvironmentValues = EnvironmentValues()) -> [(title: String, role: ButtonRole?, action: @MainActor () -> Void)] {
        flatten(view).compactMap { view in
            guard let button = unmodified(view) as? any _ButtonProtocol else { return nil }
            return (text(in: button.anyLabel, environment: environment) ?? "", button.anyRole, button.anyAction)
        }
    }
}

protocol _ModifiedContentProtocol {}
extension ModifiedContent: _ModifiedContentProtocol {}

protocol _LabelProtocol {
    var anyTitle: any View { get }
    var anyIcon: any View { get }
}

extension Label: _LabelProtocol {
    var anyTitle: any View { title }
    var anyIcon: any View { icon }
}
