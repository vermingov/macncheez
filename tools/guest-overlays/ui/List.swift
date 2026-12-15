// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestPanels
import SwiftUI

public protocol ListStyle {}
public struct SidebarListStyle: ListStyle {
    public init() {}
}
private enum SidebarKey: EnvironmentKey {
    static var defaultValue: Bool { false }
}
extension EnvironmentValues {
    fileprivate var sidebar: Bool {
        get { self[SidebarKey.self] }
        set { self[SidebarKey.self] = newValue }
    }
}
extension View {
    public func listStyle<S: ListStyle>(_ style: S) -> some View {
        environment(\.sidebar, style is SidebarListStyle)
    }
}

public struct List<SelectionValue: Hashable, Content: View>: View {
    private let selection: Binding<SelectionValue?>?
    private let content: Content
    public init(selection: Binding<SelectionValue?>?, content: () -> Content) {
        self.selection = selection
        self.content = content()
    }
    public var body: some View {
        EnvironmentReader { env in
            let root = ListRoot(selection: selection, sidebar: env.sidebar, enabled: env.isEnabled)
            return ScrollView { _VariadicView.Tree(root) { content } }.withStandardScrollBackground()
        }
    }
}

private struct ListRoot<Value: Hashable>: _VariadicView_UnaryViewRoot {
    let selection: Binding<Value?>?
    let sidebar: Bool
    let enabled: Bool

    func body(children: _VariadicView_Children) -> some View {
        Rows(children: children, gap: sidebar ? 2 : 0, alignment: 0) { child in
            let row = child.padding(CGFloat(sidebar ? 6 : 4))
                .frame(minWidth: CGFloat(0), idealWidth: nil, maxWidth: CGFloat(.infinity),
                       minHeight: nil, idealHeight: nil, maxHeight: nil, alignment: .leading)
            guard let selection,
                  let tag = child.traits.tag(for: Value.self) ?? child.id(as: Value.self) else {
                return AnyView(row)
            }
            let highlight = SelectionBackground { selection.wrappedValue == tag }
            return AnyView(row.background(highlight, alignment: .center)
                .contentShape(Rectangle(), eoFill: false).onTapGesture(count: 1) {
                if enabled && selection.wrappedValue != tag { selection.wrappedValue = tag }
            })
        }
    }
}

struct SelectionBackground: NSViewRepresentable {
    let selected: () -> Bool
    func makeNSView(context: NSViewRepresentableContext<Self>) -> DarlingSelection {
        DarlingSelection(frame: CGRect())
    }
    func updateNSView(_ view: DarlingSelection, context: NSViewRepresentableContext<Self>) {
        view.observe(selected)
    }
    static func dismantleNSView(_ view: DarlingSelection, coordinator: ()) {
        view.observe(nil)
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: DarlingSelection,
                      context: NSViewRepresentableContext<Self>) -> CGSize? {
        CGSize(width: proposal.width?.native ?? 0, height: proposal.height?.native ?? 0)
    }
}
