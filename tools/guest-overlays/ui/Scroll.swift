// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import SwiftUI
import GuestPanels

public struct ScrollAnchorRole: Equatable, Sendable {
    private let initial: Bool
    public static var initialOffset: Self { Self(initial: true) }
    public static var sizeChanges: Self { Self(initial: false) }
}
private struct DefaultAnchors {
    var initial: UnitPoint?
    var resize: UnitPoint?
    func install(on scroll: DarlingScroll) {
        func point(_ anchor: UnitPoint?) -> CGPoint {
            CGPoint(x: anchor?.x.native ?? .nan, y: anchor?.y.native ?? .nan)
        }
        scroll.setInitialAnchor(point(initial), resizeAnchor: point(resize))
    }
}
private enum DefaultAnchorKey: EnvironmentKey {
    static var defaultValue: DefaultAnchors { DefaultAnchors() }
}
extension EnvironmentValues {
    fileprivate var defaultAnchors: DefaultAnchors {
        get { self[DefaultAnchorKey.self] }
        set { self[DefaultAnchorKey.self] = newValue }
    }
}
extension View {
    public func defaultScrollAnchor(_ anchor: UnitPoint?, for role: ScrollAnchorRole) -> some View {
        transformEnvironment(\.defaultAnchors) { anchors in
            if role == .initialOffset { anchors.initial = anchor }
            else { anchors.resize = anchor }
        }
    }
}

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
        context.environment.defaultAnchors.install(on: scroll)
        configureScroll(scroll, NSHostingView(rootView: content), Int32(axes.rawValue),
                        context.environment.indicators.mask(defaults: indicators))
        observeScroll(scroll, environment: context.environment)
        return scroll
    }
    func updateNSView(_ scroll: DarlingScroll, context: NSViewRepresentableContext<Self>) {
        if let host = scroll.documentView() as? NSHostingView<Content> {
            context.environment.defaultAnchors.install(on: scroll)
            host.rootView = content
            configureScroll(scroll, host, Int32(axes.rawValue),
                        context.environment.indicators.mask(defaults: indicators))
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

struct Rows: NSViewRepresentable {
    let children: _VariadicView_Children
    let gap: Double
    let alignment: Double
    var decorate: ((_VariadicView_Children.Element) -> AnyView)?
    func makeNSView(context: NSViewRepresentableContext<Self>) -> DarlingRows {
        let rows = DarlingRows(frame: CGRect())
        updateNSView(rows, context: context)
        return rows
    }
    func updateNSView(_ rows: DarlingRows, context: NSViewRepresentableContext<Self>) {
        rows.fillWidth = decorate != nil
        rows.setIdentifiers(RowIDs(children))
        setRows(rows, children.endIndex - children.startIndex, gap, alignment) { index in
            let child = children[index + children.startIndex]
            if let decorate { return NSHostingView(rootView: decorate(child)) }
            return NSHostingView(rootView: child)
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
    scroll.setDrawsBackground(environment.drawsScrollBackground(default: false))
    environment.reader?.register(scroll)
    let changes = environment.geometryAction, phases = environment.phaseAction
    let binding = environment.positionBinding
    let alignment = environment.scrollAlignment
    if let binding {
        scroll.setPositionUpdate { view in
            let position = binding.wrappedValue
            guard let request = position.request else { return }
            if let move = request.move {
                move(view, alignment)
            } else {
                view.applyPosition(request, x: request.x, y: request.y, edge: request.edge)
            }
        }
    } else {
        scroll.setPositionUpdate(nil)
    }
    guard changes != nil || phases != nil || binding != nil else {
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
        if let binding, newPhase == 2 || newPhase == 3,
           !binding.wrappedValue.isPositionedByUser {
            binding.wrappedValue.isPositionedByUser = true
        }
        if oldPhase != newPhase {
            phases?(states[Int(oldPhase)], states[Int(newPhase)], ScrollPhaseChangeContext(geometry: now))
        }
    }
}

// An immutable request preserves value semantics while distinguishing two
// successive moves to the same point after an intervening user scroll.
private final class PositionRequest {
    let x: Double
    let y: Double
    let edge: Int32
    let id: AnyHashable?
    let move: ((DarlingScroll, UnitPoint?) -> Void)?
    init(x: Double = .nan, y: Double = .nan, edge: Int32 = -1,
         id: AnyHashable? = nil, move: ((DarlingScroll, UnitPoint?) -> Void)? = nil) {
        self.id = id
        self.move = move
        self.x = x
        self.y = y
        self.edge = edge
    }
}

public struct ScrollPosition {
    private let idType: Any.Type
    fileprivate var request: PositionRequest?
    public var isPositionedByUser: Bool = false {
        didSet { if isPositionedByUser { request = nil } }
    }
    public init() { idType = Never.self }
    public init<ID: Hashable & Sendable>(idType: ID.Type) {
        self.idType = idType
    }
    public func viewID<ID: Hashable & Sendable>(type: ID.Type) -> ID? {
        guard idType == ID.self || idType == Never.self else { return nil }
        return request?.id?.base as? ID
    }
    public mutating func scrollTo<ID: Hashable & Sendable>(id: ID, anchor: UnitPoint? = nil) {
        request = PositionRequest(id: AnyHashable(id)) { view, alignment in
            _ = Reader.reveal(id, in: view, anchor: anchor ?? alignment)
        }
        isPositionedByUser = false
    }
    public mutating func scrollTo(y: CGFloat) {
        guard y.native.isFinite else { return }
        request = PositionRequest(y: y.native)
        isPositionedByUser = false
    }
    public mutating func scrollTo(x: CGFloat) {
        guard x.native.isFinite else { return }
        request = PositionRequest(x: x.native)
        isPositionedByUser = false
    }
    public mutating func scrollTo(edge: Edge) {
        let index: Int32 = switch edge {
        case .top: 0
        case .leading: 1
        case .bottom: 2
        case .trailing: 3
        }
        request = PositionRequest(edge: index)
        isPositionedByUser = false
    }
}

private enum ScrollAlignmentKey: EnvironmentKey {
    static var defaultValue: UnitPoint? { nil }
}
private enum PositionKey: EnvironmentKey {
    static var defaultValue: Binding<ScrollPosition>? { nil }
}
extension EnvironmentValues {
    fileprivate var scrollAlignment: UnitPoint? {
        get { self[ScrollAlignmentKey.self] }
        set { self[ScrollAlignmentKey.self] = newValue }
    }
    fileprivate var positionBinding: Binding<ScrollPosition>? {
        get { self[PositionKey.self] }
        set { self[PositionKey.self] = newValue }
    }
}
extension View {
    public func scrollPosition(_ position: Binding<ScrollPosition>, anchor: UnitPoint? = nil) -> some View {
        // An anchor controls view-ID alignment. Absolute points and edges
        // are already expressed in the scroll view's own coordinates.
        environment(\.positionBinding, position).environment(\.scrollAlignment, anchor)
    }
}

public struct ScrollIndicatorVisibility: Equatable, Sendable {
    private enum Choice: Sendable { case automatic, visible, hidden, never }
    private let choice: Choice
    public static var automatic: Self { Self(choice: .automatic) }
    public static var visible: Self { Self(choice: .visible) }
    public static var hidden: Self { Self(choice: .hidden) }
    public static var never: Self { Self(choice: .never) }
}
private struct Indicators {
    var horizontal = ScrollIndicatorVisibility.automatic
    var vertical = ScrollIndicatorVisibility.automatic
    func mask(defaults: Bool) -> Int32 {
        func show(_ value: ScrollIndicatorVisibility) -> Bool {
            value == .automatic ? defaults : value == .visible
        }
        return (show(horizontal) ? 1 : 0) | (show(vertical) ? 2 : 0)
    }
}
private enum IndicatorKey: EnvironmentKey {
    static var defaultValue: Indicators { Indicators() }
}
extension EnvironmentValues {
    fileprivate var indicators: Indicators {
        get { self[IndicatorKey.self] }
        set { self[IndicatorKey.self] = newValue }
    }
}
extension View {
    public func scrollIndicators(_ visibility: ScrollIndicatorVisibility,
                                 axes: Axis.Set = [.horizontal, .vertical]) -> some View {
        transformEnvironment(\.indicators) { values in
            if axes.contains(.horizontal), values.horizontal != .never { values.horizontal = visibility }
            if axes.contains(.vertical), values.vertical != .never { values.vertical = visibility }
        }
    }
}

// The variadic list supplies identities without instantiating the views of
// off-screen rows. Geometry is measured for visible rows and estimated for
// unseen ones. Correct the offset once the target has entered the viewport.
private final class RowIDs {
    let children: _VariadicView_Children
    private var last: (id: AnyHashable, index: Int)?
    init(_ children: _VariadicView_Children) { self.children = children }
    func index<ID: Hashable>(of id: ID) -> Int? {
        let key = AnyHashable(id)
        if let last, last.id == key { return last.index }
        for i in children.startIndex..<children.endIndex {
            let item = children[i]
            if item.id(as: ID.self) == id || item.id == key {
                let index = i - children.startIndex
                last = (key, index)
                return index
            }
        }
        return nil
    }
}
private final class ScrollReference {
    weak var scroll: DarlingScroll?
    init(_ scroll: DarlingScroll) { self.scroll = scroll }
}
private final class Reader {
    var views: [ScrollReference] = []
    func register(_ view: DarlingScroll) {
        views.removeAll { $0.scroll == nil }
        if !views.contains(where: { $0.scroll === view }) { views.append(ScrollReference(view)) }
    }

    func scrollTo<ID: Hashable>(_ id: ID, anchor: UnitPoint?) {
        for reference in views {
            if let scroll = reference.scroll, Self.reveal(id, in: scroll, anchor: anchor) { return }
        }
    }

    static func reveal<ID: Hashable>(_ id: ID, in scroll: DarlingScroll, anchor: UnitPoint?) -> Bool {
        guard scroll.window() != nil,
              let document = scroll.documentView(),
              let rows = findChild(document, DarlingRows.self) as? DarlingRows,
              let identifiers = rows.identifiers() as? RowIDs,
              let index = identifiers.index(of: id) else { return false }
        let clip = scroll.contentView()
        for _ in 0..<2 {
            let frame = document.convert(rows.frame(forRow: index), from: rows)
            let offset = clip.bounds.origin.y
            let travel = clip.bounds.size.height - frame.size.height
            let y: Double
            if let anchor {
                y = frame.origin.y - travel * anchor.y.native
            } else if frame.origin.y < offset {
                y = frame.origin.y
            } else {
                y = max(offset, frame.origin.y - travel)
            }
            if abs(offset - y) < 0.5 { break }
            let request = PositionRequest(y: y)
            scroll.applyPosition(request, x: .nan, y: y, edge: -1)
        }
        return true
    }
}
private enum ReaderKey: EnvironmentKey {
    static var defaultValue: Reader? { nil }
}
extension EnvironmentValues {
    fileprivate var reader: Reader? {
        get { self[ReaderKey.self] }
        set { self[ReaderKey.self] = newValue }
    }
}
public struct ScrollViewProxy {
    fileprivate let reader: Reader
    public func scrollTo<ID: Hashable>(_ id: ID, anchor: UnitPoint? = nil) {
        reader.scrollTo(id, anchor: anchor)
    }
}
@frozen public struct ScrollViewReader<Content: View>: View {
    public var content: (ScrollViewProxy) -> Content
    public init(content: @escaping (ScrollViewProxy) -> Content) { self.content = content }
    public var body: some View {
        let reader = Reader()
        return content(ScrollViewProxy(reader: reader)).environment(\.reader, reader)
    }
}

private enum ScrollBackgroundKey: EnvironmentKey {
    static var defaultValue: Visibility { .automatic }
}
extension EnvironmentValues {
    var scrollBackground: Visibility {
        get { self[ScrollBackgroundKey.self] }
        set { self[ScrollBackgroundKey.self] = newValue }
    }
    func drawsScrollBackground(default visible: Bool) -> Int8 {
        switch scrollBackground {
        case .automatic: visible ? 1 : 0
        case .visible: 1
        case .hidden: 0
        }
    }
}
extension View {
    public func scrollContentBackground(_ visibility: Visibility) -> some View {
        environment(\.scrollBackground, visibility)
    }
    func withStandardScrollBackground() -> some View {
        transformEnvironment(\.scrollBackground) { value in
            if value == .automatic { value = .visible }
        }
    }
}
