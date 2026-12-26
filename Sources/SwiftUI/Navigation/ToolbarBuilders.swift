// ToolbarContentBuilder's fixed-arity blocks, as iOS declares them: each joins its items in order, as the variadic
// block does.

extension ToolbarContentBuilder {
    public static func buildBlock<C0, C1>(_ c0: C0, _ c1: C1) -> some CustomizableToolbarContent
    where C0: CustomizableToolbarContent, C1: CustomizableToolbarContent {
        _ToolbarList(items: _ToolbarList.items(of: c0) + _ToolbarList.items(of: c1))
    }

    public static func buildBlock<C0, C1>(_ c0: C0, _ c1: C1) -> some ToolbarContent
    where C0: ToolbarContent, C1: ToolbarContent {
        _ToolbarList(items: _ToolbarList.items(of: c0) + _ToolbarList.items(of: c1))
    }

    public static func buildBlock<C0, C1, C2>(_ c0: C0, _ c1: C1, _ c2: C2) -> some CustomizableToolbarContent
    where C0: CustomizableToolbarContent, C1: CustomizableToolbarContent, C2: CustomizableToolbarContent {
        _ToolbarList(items: _ToolbarList.items(of: c0) + _ToolbarList.items(of: c1) + _ToolbarList.items(of: c2))
    }

    public static func buildBlock<C0, C1, C2>(_ c0: C0, _ c1: C1, _ c2: C2) -> some ToolbarContent
    where C0: ToolbarContent, C1: ToolbarContent, C2: ToolbarContent {
        _ToolbarList(items: _ToolbarList.items(of: c0) + _ToolbarList.items(of: c1) + _ToolbarList.items(of: c2))
    }

    public static func buildBlock<C0, C1, C2, C3>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3) -> some CustomizableToolbarContent
    where C0: CustomizableToolbarContent, C1: CustomizableToolbarContent, C2: CustomizableToolbarContent, C3: CustomizableToolbarContent {
        _ToolbarList(items: _ToolbarList.items(of: c0) + _ToolbarList.items(of: c1) + _ToolbarList.items(of: c2) + _ToolbarList.items(of: c3))
    }

    public static func buildBlock<C0, C1, C2, C3>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3) -> some ToolbarContent
    where C0: ToolbarContent, C1: ToolbarContent, C2: ToolbarContent, C3: ToolbarContent {
        _ToolbarList(items: _ToolbarList.items(of: c0) + _ToolbarList.items(of: c1) + _ToolbarList.items(of: c2) + _ToolbarList.items(of: c3))
    }

    public static func buildBlock<C0, C1, C2, C3, C4>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4) -> some CustomizableToolbarContent
    where C0: CustomizableToolbarContent, C1: CustomizableToolbarContent, C2: CustomizableToolbarContent, C3: CustomizableToolbarContent, C4: CustomizableToolbarContent {
        _ToolbarList(items: _ToolbarList.items(of: c0) + _ToolbarList.items(of: c1) + _ToolbarList.items(of: c2) + _ToolbarList.items(of: c3) + _ToolbarList.items(of: c4))
    }

    public static func buildBlock<C0, C1, C2, C3, C4>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4) -> some ToolbarContent
    where C0: ToolbarContent, C1: ToolbarContent, C2: ToolbarContent, C3: ToolbarContent, C4: ToolbarContent {
        _ToolbarList(items: _ToolbarList.items(of: c0) + _ToolbarList.items(of: c1) + _ToolbarList.items(of: c2) + _ToolbarList.items(of: c3) + _ToolbarList.items(of: c4))
    }

    public static func buildBlock<C0, C1, C2, C3, C4, C5>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5) -> some CustomizableToolbarContent
    where C0: CustomizableToolbarContent, C1: CustomizableToolbarContent, C2: CustomizableToolbarContent, C3: CustomizableToolbarContent, C4: CustomizableToolbarContent, C5: CustomizableToolbarContent {
        _ToolbarList(items: _ToolbarList.items(of: c0) + _ToolbarList.items(of: c1) + _ToolbarList.items(of: c2) + _ToolbarList.items(of: c3) + _ToolbarList.items(of: c4) + _ToolbarList.items(of: c5))
    }

    public static func buildBlock<C0, C1, C2, C3, C4, C5>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5) -> some ToolbarContent
    where C0: ToolbarContent, C1: ToolbarContent, C2: ToolbarContent, C3: ToolbarContent, C4: ToolbarContent, C5: ToolbarContent {
        _ToolbarList(items: _ToolbarList.items(of: c0) + _ToolbarList.items(of: c1) + _ToolbarList.items(of: c2) + _ToolbarList.items(of: c3) + _ToolbarList.items(of: c4) + _ToolbarList.items(of: c5))
    }

    public static func buildBlock<C0, C1, C2, C3, C4, C5, C6>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6) -> some CustomizableToolbarContent
    where C0: CustomizableToolbarContent, C1: CustomizableToolbarContent, C2: CustomizableToolbarContent, C3: CustomizableToolbarContent, C4: CustomizableToolbarContent, C5: CustomizableToolbarContent, C6: CustomizableToolbarContent {
        _ToolbarList(items: _ToolbarList.items(of: c0) + _ToolbarList.items(of: c1) + _ToolbarList.items(of: c2) + _ToolbarList.items(of: c3) + _ToolbarList.items(of: c4) + _ToolbarList.items(of: c5) + _ToolbarList.items(of: c6))
    }

    public static func buildBlock<C0, C1, C2, C3, C4, C5, C6>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6) -> some ToolbarContent
    where C0: ToolbarContent, C1: ToolbarContent, C2: ToolbarContent, C3: ToolbarContent, C4: ToolbarContent, C5: ToolbarContent, C6: ToolbarContent {
        _ToolbarList(items: _ToolbarList.items(of: c0) + _ToolbarList.items(of: c1) + _ToolbarList.items(of: c2) + _ToolbarList.items(of: c3) + _ToolbarList.items(of: c4) + _ToolbarList.items(of: c5) + _ToolbarList.items(of: c6))
    }

    public static func buildBlock<C0, C1, C2, C3, C4, C5, C6, C7>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7) -> some CustomizableToolbarContent
    where C0: CustomizableToolbarContent, C1: CustomizableToolbarContent, C2: CustomizableToolbarContent, C3: CustomizableToolbarContent, C4: CustomizableToolbarContent, C5: CustomizableToolbarContent, C6: CustomizableToolbarContent, C7: CustomizableToolbarContent {
        _ToolbarList(items: _ToolbarList.items(of: c0) + _ToolbarList.items(of: c1) + _ToolbarList.items(of: c2) + _ToolbarList.items(of: c3) + _ToolbarList.items(of: c4) + _ToolbarList.items(of: c5) + _ToolbarList.items(of: c6) + _ToolbarList.items(of: c7))
    }

    public static func buildBlock<C0, C1, C2, C3, C4, C5, C6, C7>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7) -> some ToolbarContent
    where C0: ToolbarContent, C1: ToolbarContent, C2: ToolbarContent, C3: ToolbarContent, C4: ToolbarContent, C5: ToolbarContent, C6: ToolbarContent, C7: ToolbarContent {
        _ToolbarList(items: _ToolbarList.items(of: c0) + _ToolbarList.items(of: c1) + _ToolbarList.items(of: c2) + _ToolbarList.items(of: c3) + _ToolbarList.items(of: c4) + _ToolbarList.items(of: c5) + _ToolbarList.items(of: c6) + _ToolbarList.items(of: c7))
    }

    public static func buildBlock<C0, C1, C2, C3, C4, C5, C6, C7, C8>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8) -> some CustomizableToolbarContent
    where C0: CustomizableToolbarContent, C1: CustomizableToolbarContent, C2: CustomizableToolbarContent, C3: CustomizableToolbarContent, C4: CustomizableToolbarContent, C5: CustomizableToolbarContent, C6: CustomizableToolbarContent, C7: CustomizableToolbarContent, C8: CustomizableToolbarContent {
        _ToolbarList(items: _ToolbarList.items(of: c0) + _ToolbarList.items(of: c1) + _ToolbarList.items(of: c2) + _ToolbarList.items(of: c3) + _ToolbarList.items(of: c4) + _ToolbarList.items(of: c5) + _ToolbarList.items(of: c6) + _ToolbarList.items(of: c7) + _ToolbarList.items(of: c8))
    }

    public static func buildBlock<C0, C1, C2, C3, C4, C5, C6, C7, C8>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8) -> some ToolbarContent
    where C0: ToolbarContent, C1: ToolbarContent, C2: ToolbarContent, C3: ToolbarContent, C4: ToolbarContent, C5: ToolbarContent, C6: ToolbarContent, C7: ToolbarContent, C8: ToolbarContent {
        _ToolbarList(items: _ToolbarList.items(of: c0) + _ToolbarList.items(of: c1) + _ToolbarList.items(of: c2) + _ToolbarList.items(of: c3) + _ToolbarList.items(of: c4) + _ToolbarList.items(of: c5) + _ToolbarList.items(of: c6) + _ToolbarList.items(of: c7) + _ToolbarList.items(of: c8))
    }

    public static func buildBlock<C0, C1, C2, C3, C4, C5, C6, C7, C8, C9>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8, _ c9: C9) -> some CustomizableToolbarContent
    where C0: CustomizableToolbarContent, C1: CustomizableToolbarContent, C2: CustomizableToolbarContent, C3: CustomizableToolbarContent, C4: CustomizableToolbarContent, C5: CustomizableToolbarContent, C6: CustomizableToolbarContent, C7: CustomizableToolbarContent, C8: CustomizableToolbarContent, C9: CustomizableToolbarContent {
        _ToolbarList(items: _ToolbarList.items(of: c0) + _ToolbarList.items(of: c1) + _ToolbarList.items(of: c2) + _ToolbarList.items(of: c3) + _ToolbarList.items(of: c4) + _ToolbarList.items(of: c5) + _ToolbarList.items(of: c6) + _ToolbarList.items(of: c7) + _ToolbarList.items(of: c8) + _ToolbarList.items(of: c9))
    }

    public static func buildBlock<C0, C1, C2, C3, C4, C5, C6, C7, C8, C9>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8, _ c9: C9) -> some ToolbarContent
    where C0: ToolbarContent, C1: ToolbarContent, C2: ToolbarContent, C3: ToolbarContent, C4: ToolbarContent, C5: ToolbarContent, C6: ToolbarContent, C7: ToolbarContent, C8: ToolbarContent, C9: ToolbarContent {
        _ToolbarList(items: _ToolbarList.items(of: c0) + _ToolbarList.items(of: c1) + _ToolbarList.items(of: c2) + _ToolbarList.items(of: c3) + _ToolbarList.items(of: c4) + _ToolbarList.items(of: c5) + _ToolbarList.items(of: c6) + _ToolbarList.items(of: c7) + _ToolbarList.items(of: c8) + _ToolbarList.items(of: c9))
    }

    public static func buildIf<Content: CustomizableToolbarContent>(_ content: Content?) -> Content? { content }

    public static func buildIf<Content: ToolbarContent>(_ content: Content?) -> Content? { content }
}
