// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import SwiftUI
import GuestPanels

public struct ScrollView<Content: View>: View {
    public var axes: Axis.Set
    public var showsIndicators: Bool
    public var content: Content
    public init(_ axes: Axis.Set = .vertical, showsIndicators: Bool = true, content: () -> Content) {
        self.axes = axes
        self.showsIndicators = showsIndicators
        self.content = content()
    }
    public var body: some View {
        ScrollContainer(axes: axes, indicators: showsIndicators, content: content)
    }
}

private struct ScrollContainer<Content: View>: NSViewRepresentable {
    let axes: Axis.Set
    let indicators: Bool
    let content: Content
    func makeNSView(context: NSViewRepresentableContext<Self>) -> DarlingScroll {
        let scroll = DarlingScroll(frame: CGRect())
        configureScroll(scroll, NSHostingView(rootView: content), Int32(axes.rawValue), indicators)
        return scroll
    }
    func updateNSView(_ scroll: DarlingScroll, context: NSViewRepresentableContext<Self>) {
        if let host = scroll.documentView() as? NSHostingView<Content> {
            host.rootView = content
            configureScroll(scroll, host, Int32(axes.rawValue), indicators)
        }
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: DarlingScroll,
                      context: NSViewRepresentableContext<Self>) -> CGSize? {
        let size = nsView.documentView()?.intrinsicContentSize() ?? CGSize()
        return CGSize(width: proposal.width?.native ?? max(0, size.width),
                      height: proposal.height?.native ?? max(0, size.height))
    }
}

public struct PinnedScrollableViews: OptionSet {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
    public static let sectionHeaders = Self(rawValue: 1)
    public static let sectionFooters = Self(rawValue: 2)
}

public struct LazyVStack<Content: View>: View {
    private let root: LazyRoot
    private let content: Content
    public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil,
                pinnedViews: PinnedScrollableViews = [], content: () -> Content) {
        root = LazyRoot(alignment: alignment, spacing: spacing, pinned: pinnedViews)
        self.content = content()
    }
    public var body: some View { _VariadicView.Tree(root) { content } }
}

private struct LazyRoot: _VariadicView_UnaryViewRoot {
    let alignment: HorizontalAlignment
    let spacing: CGFloat?
    let pinned: PinnedScrollableViews
    func body(children: _VariadicView_Children) -> some View {
        Rows(children: children, gap: spacing?.native ?? 8,
             alignment: alignment == .leading ? 0 : alignment == .trailing ? 1 : 0.5)
    }
}

private struct Rows: NSViewRepresentable {
    let children: _VariadicView_Children
    let gap: Double
    let alignment: Double
    func makeNSView(context: NSViewRepresentableContext<Self>) -> DarlingRows {
        let rows = DarlingRows(frame: CGRect())
        updateNSView(rows, context: context)
        return rows
    }
    func updateNSView(_ rows: DarlingRows, context: NSViewRepresentableContext<Self>) {
        setRows(rows, children.endIndex - children.startIndex, gap, alignment) { index in
            NSHostingView(rootView: children[index + children.startIndex])
        }
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: DarlingRows,
                      context: NSViewRepresentableContext<Self>) -> CGSize? {
        var size = nsView.intrinsicContentSize()
        size.width = proposal.width?.native ?? size.width
        return size
    }
}
