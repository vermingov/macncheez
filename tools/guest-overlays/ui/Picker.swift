// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestPanels
import SwiftUI

public protocol PickerStyle {}
public struct RadioGroupPickerStyle: PickerStyle {
    public init() {}
}
public struct SegmentedPickerStyle: PickerStyle {
    public init() {}
}
private enum SegmentsKey: EnvironmentKey {
    static var defaultValue: Bool { false }
}
extension EnvironmentValues {
    fileprivate var segmented: Bool {
        get { self[SegmentsKey.self] }
        set { self[SegmentsKey.self] = newValue }
    }
}
extension View {
    public func pickerStyle<S: PickerStyle>(_ style: S) -> some View {
        environment(\.segmented, style is SegmentedPickerStyle)
    }
}

public struct Picker<Label: View, SelectionValue: Hashable, Content: View>: View {
    private let label: Label
    private let selection: Binding<SelectionValue>
    private let content: Content
    public init(selection: Binding<SelectionValue>, content: () -> Content, label: () -> Label) {
        self.label = label()
        self.selection = selection
        self.content = content()
    }
    public var body: some View {
        EnvironmentReader { env in
            let root = Options(selection: selection, segmented: env.segmented, enabled: env.isEnabled)
            let options = _VariadicView.Tree(root) { content }
            return Grid(horizontalSpacing: CGFloat(8)) { GridRow { TupleView((label, options)) } }
        }
    }
}
extension Picker where Label == Text {
    @_silgen_name("$s7SwiftUI6PickerVA2A4TextVRszrlE_9selection7contentACyAEq_q0_GAA18LocalizedStringKeyV_AA7BindingVyq_Gq0_yXEtcfC")
    public init(_ title: LocalizedStringKey, selection: Binding<SelectionValue>, content: () -> Content) {
        self.init(selection: selection, content: content) {
            Text(title, tableName: nil, bundle: nil, comment: nil)
        }
    }
    @_silgen_name("$s7SwiftUI6PickerVA2A4TextVRszrlE_9selection7contentACyAEq_q0_Gqd___AA7BindingVyq_Gq0_yXEtcSyRd__lufC")
    public init<S: StringProtocol>(_ title: S, selection: Binding<SelectionValue>, content: () -> Content) {
        self.init(selection: selection, content: content) { Text(verbatim: String(title)) }
    }
}

private struct Options<Value: Hashable>: _VariadicView_UnaryViewRoot {
    let selection: Binding<Value>
    let segmented: Bool
    let enabled: Bool

    func body(children: _VariadicView_Children) -> some View {
        let options = ForEach(children.startIndex..<children.endIndex) { index in
            option(children[index])
        }
        if segmented {
            return AnyView(Grid(horizontalSpacing: CGFloat(1)) { GridRow { options } })
        }
        return AnyView(Grid(alignment: .leading, verticalSpacing: CGFloat(5)) { options })
    }

    private func option(_ child: _VariadicView_Children.Element) -> AnyView {
        guard let tag = child.traits.tag(for: Value.self) ?? child.id(as: Value.self) else {
            return AnyView(child)
        }
        let selected = { selection.wrappedValue == tag }
        let choose = {
            if enabled && !selected() { selection.wrappedValue = tag }
        }
        if segmented {
            let item = child.padding(CGFloat(6))
                .background(Color.black.opacity(0.08), alignment: .center)
                .background(SelectionBackground(selected: selected), alignment: .center)
                .contentShape(Rectangle(), eoFill: false)
                .onTapGesture(count: 1, perform: choose)
            return AnyView(item)
        }
        let radio = Radio(selected: selected, choose: choose, enabled: enabled)
        return AnyView(Grid(horizontalSpacing: CGFloat(4)) {
            GridRow { TupleView((radio, child.onTapGesture(count: 1, perform: choose))) }
        })
    }
}

private struct Radio: NSViewRepresentable {
    let selected: () -> Bool
    let choose: () -> Void
    let enabled: Bool
    func makeNSView(context: NSViewRepresentableContext<Self>) -> DarlingRadio {
        DarlingRadio(frame: CGRect())
    }
    func updateNSView(_ view: DarlingRadio, context: NSViewRepresentableContext<Self>) {
        view.bindValue({ selected() ? 1 : 0 }, change: choose, enabled: enabled)
    }
    static func dismantleNSView(_ view: DarlingRadio, coordinator: ()) {
        view.bindValue(nil, change: nil, enabled: false)
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: DarlingRadio,
                      context: NSViewRepresentableContext<Self>) -> CGSize? {
        CGSize(width: 18, height: 18)
    }
}

// Keep both traits on the same child. Excluding the optional version
// explicitly clears it so that it cannot leak in from an earlier modifier.
@frozen public struct _TagTraitWritingModifier<Value: Hashable>: ViewModifier {
    public let value: Value
    public let includeOptional: Bool
    public func body(content: _ViewModifier_Content<Self>) -> some View {
        let optional: TagValueTraitKey<Value?>.Value = includeOptional ? .tagged(value) : .untagged
        return content._trait(TagValueTraitKey<Value>.self, .tagged(value))
            ._trait(TagValueTraitKey<Value?>.self, optional)
    }
}
extension View {
    public func tag<V: Hashable>(_ tag: V, includeOptional: Bool = true) -> some View {
        modifier(_TagTraitWritingModifier(value: tag, includeOptional: includeOptional))
    }
}
