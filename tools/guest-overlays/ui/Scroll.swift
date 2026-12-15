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
        observeScroll(scroll, environment: context.environment)
        return scroll
    }
    func updateNSView(_ scroll: DarlingScroll, context: NSViewRepresentableContext<Self>) {
        if let host = scroll.documentView() as? NSHostingView<Content> {
            host.rootView = content
            configureScroll(scroll, host, Int32(axes.rawValue), indicators)
            observeScroll(scroll, environment: context.environment)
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

@frozen public enum ScrollPhase: Equatable, Sendable {
    case idle, tracking, interacting, decelerating, animating
    public var isScrolling: Bool { self != .idle }
    public static func == (lhs: Self, rhs: Self) -> Bool {
        switch (lhs, rhs) {
        case (.idle, .idle), (.tracking, .tracking), (.interacting, .interacting),
             (.decelerating, .decelerating), (.animating, .animating): return true
        default: return false
        }
    }
}

public struct ScrollPhaseChangeContext {
    public let geometry: ScrollGeometry
}

private typealias PhaseAction = (ScrollPhase, ScrollPhase, ScrollPhaseChangeContext) -> Void
private typealias GeometryAction = (ScrollGeometry, ScrollGeometry) -> Void
private enum PhaseKey: EnvironmentKey {
    static var defaultValue: PhaseAction? { nil }
}
private enum GeometryKey: EnvironmentKey {
    static var defaultValue: GeometryAction? { nil }
}
extension EnvironmentValues {
    fileprivate var phaseAction: PhaseAction? {
        get { self[PhaseKey.self] }
        set { self[PhaseKey.self] = newValue }
    }
    fileprivate var geometryAction: GeometryAction? {
        get { self[GeometryKey.self] }
        set { self[GeometryKey.self] = newValue }
    }
}

extension View {
    public func onScrollPhaseChange(
        _ action: @escaping (ScrollPhase, ScrollPhase, ScrollPhaseChangeContext) -> Void
    ) -> some View {
        environment(\.phaseAction, action)
    }
    public func onScrollPhaseChange(
        _ action: @escaping (ScrollPhase, ScrollPhase) -> Void
    ) -> some View {
        onScrollPhaseChange { old, new, _ in action(old, new) }
    }
    public func onScrollGeometryChange<T: Equatable>(
        for type: T.Type, of transform: @escaping (ScrollGeometry) -> T,
        action: @escaping (T, T) -> Void
    ) -> some View {
        environment(\.geometryAction) { before, after in
            let old = transform(before), new = transform(after)
            if old != new { action(old, new) }
        }
    }
}

private func observeScroll(_ scroll: DarlingScroll, environment: EnvironmentValues) {
    let changes = environment.geometryAction, phases = environment.phaseAction
    guard changes != nil || phases != nil else {
        scroll.setObserver(nil)
        return
    }
    let states: [ScrollPhase] = [.idle, .tracking, .interacting, .decelerating]
    scroll.setObserver { oldPhase, newPhase, oldClip, newClip, oldSize, newSize in
        let now = ScrollGeometry(contentOffset: newClip.origin, contentSize: newSize,
                                 contentInsets: EdgeInsets(), containerSize: newClip.size)
        if let changes {
            let previous = ScrollGeometry(contentOffset: oldClip.origin, contentSize: oldSize,
                                          contentInsets: EdgeInsets(), containerSize: oldClip.size)
            changes(previous, now)
        }
        if oldPhase != newPhase {
            phases?(states[Int(oldPhase)], states[Int(newPhase)], ScrollPhaseChangeContext(geometry: now))
        }
    }
}
