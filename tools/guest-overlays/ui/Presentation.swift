// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestPanels
import SwiftUI

public struct DismissAction {
    fileprivate let action: () -> Void
    public func callAsFunction() { action() }
}
private enum DismissKey: EnvironmentKey {
    static var defaultValue: DismissAction { DismissAction {} }
}
extension EnvironmentValues {
    public var dismiss: DismissAction {
        @_silgen_name("$s7SwiftUI17EnvironmentValuesV7dismissAA13DismissActionVvg")
        get { self[DismissKey.self] }
    }
}

private struct Sheet<Content: View>: NSViewRepresentable {
    let identity: () -> AnyHashable?
    let clear: () -> Void
    let onDismiss: (() -> Void)?
    let content: () -> Content?

    final class Coordinator {
        weak var parent: NSWindow?
        var sheet: NSWindow?
        var active: AnyHashable?
        var source: Sheet
        var refreshContent: ((Content, EnvironmentValues) -> Void)?
        init(_ value: Sheet) { source = value }

        func end() {
            if let sheet, let parent, parent.attachedSheet() === sheet {
                parent.endSheet(sheet)
            }
        }

        func finished(_ window: NSWindow) {
            guard sheet === window else { return }
            let previous = active
            let value = source
            sheet = nil
            parent = nil
            active = nil
            refreshContent = nil
            if value.identity() == previous { value.clear() }
            window.close()
            value.onDismiss?()
        }

        func update(_ window: NSWindow?, _ value: Sheet, _ environment: EnvironmentValues, _ changed: Bool) {
            if sheet != nil && (active != value.identity() || window !== parent) {
                end()
            }
            source = value
            guard let window, let key = value.identity() else { return }
            if sheet != nil {
                if changed, let body = value.content() { refreshContent?(body, environment) }
                return
            }
            guard window.attachedSheet() == nil, let body = value.content() else { return }
            // Each presentation gets its own action. Retained actions must
            // never dismiss a replacement sheet, even with the same item ID.
            weak var presented: NSWindow?
            let dismiss = DismissAction { [weak self] in
                guard let self, let presented, self.sheet === presented else { return }
                self.end()
            }
            func root(_ body: Content, _ environment: EnvironmentValues) -> some View {
                body.presentationSurface().transformEnvironment(\.self) { values in
                    values = environment
                    values[DismissKey.self] = dismiss
                }
            }
            let host = NSHostingView(rootView: root(body, environment))
            let panel = createSheet(host)
            presented = panel
            parent = window
            sheet = panel
            active = key
            refreshContent = { [weak host] body, values in host?.rootView = root(body, values) }
            showSheet(window, panel) { [weak self, weak panel] in
                if let panel { self?.finished(panel) }
            }
            host.layout()
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: NSViewRepresentableContext<Self>) -> DarlingPresentationAnchor {
        DarlingPresentationAnchor(frame: CGRect())
    }
    func updateNSView(_ view: DarlingPresentationAnchor, context: NSViewRepresentableContext<Self>) {
        let environment = context.environment
        view.configure { [weak coordinator = context.coordinator] window, changed in
            coordinator?.update(window, self, environment, changed)
        }
    }
    static func dismantleNSView(_ view: DarlingPresentationAnchor, coordinator: Coordinator) {
        view.configure(nil)
        coordinator.end()
    }
}

extension View {
    public func sheet<Content: View>(
        isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, content: @escaping () -> Content
    ) -> some View {
        overlay(Sheet(identity: { isPresented.wrappedValue ? AnyHashable(true) : nil },
                      clear: { isPresented.wrappedValue = false }, onDismiss: onDismiss,
                      content: { content() }), alignment: .center)
    }

    public func sheet<Item: Identifiable, Content: View>(
        item: Binding<Item?>, onDismiss: (() -> Void)? = nil, content: @escaping (Item) -> Content
    ) -> some View {
        overlay(Sheet(identity: { item.wrappedValue.map { AnyHashable($0.id) } },
                      clear: { item.wrappedValue = nil }, onDismiss: onDismiss,
                      content: { item.wrappedValue.map(content) }), alignment: .center)
    }
}

package struct WindowDestination {
    package let content: AnyView
    package let environment: EnvironmentValues
    package let size: CGSize
    package let unique: Bool
    package init(content: AnyView, environment: EnvironmentValues, size: CGSize, unique: Bool) {
        self.content = content
        self.environment = environment
        self.size = size
        self.unique = unique
    }
    fileprivate static func scene(id: String) -> Self? {
        guard let item = AppGraph.shared?.rootSceneList?.items.first(where: { $0.id.description == id }) else {
            return nil
        }
        // The pinned SceneList has view payloads for window groups and
        // settings. Its singleWindow case has an empty configuration.
        let kind = Mirror(reflecting: item.value).children.first?.label
        guard kind == "windowGroup" || kind == "settings" else { return nil }
        return Self(content: item.value.view, environment: item.environment,
                    size: item.defaultSize ?? CGSize(), unique: kind == "settings")
    }
}

private final class SceneWindows {
    static let shared = SceneWindows()
    var open: [ObjectIdentifier: (String, NSWindow)] = [:]

    func present(_ id: String, _ destination: WindowDestination) {
        if destination.unique, let existing = open.values.first(where: { $0.0 == id }) {
            raiseSceneWindow(existing.1)
            return
        }
        weak var presented: NSWindow?
        let dismiss = DismissAction {
            if let presented, self.open[ObjectIdentifier(presented)] != nil { presented.close() }
        }
        let root = destination.content.transformEnvironment(\.self) { values in
            values = destination.environment
            values[DismissKey.self] = dismiss
        }
        let window = createSceneWindow(NSHostingView(rootView: root), destination.size)
        presented = window
        let key = ObjectIdentifier(window)
        open[key] = (id, window)
        showSceneWindow(window) { self.open[key] = nil }
    }
}

public struct OpenWindowAction {
    private let lookup: (String) -> WindowDestination?
    package init(lookup: @escaping (String) -> WindowDestination?) { self.lookup = lookup }
    public func callAsFunction(id: String) {
        guard let destination = lookup(id) else { return }
        SceneWindows.shared.present(id, destination)
    }
}
extension EnvironmentValues {
    public var openWindow: OpenWindowAction {
        @_silgen_name("$s7SwiftUI17EnvironmentValuesV10openWindowAA04OpenF6ActionVvg")
        get { OpenWindowAction(lookup: WindowDestination.scene) }
    }
}

public enum PopoverAttachmentAnchor {
    case rect(Anchor<CGRect>.Source)
    case point(UnitPoint)

    fileprivate var source: Anchor<CGRect>.Source {
        if case .rect(let rect) = self { return rect }
        return .bounds
    }
    fileprivate func position(in frame: CGRect) -> CGRect {
        guard case .point(let p) = self else { return frame }
        // AppKit interprets a zero-sized rectangle as the entire view.
        let x = frame.origin.x + p.x.native * frame.size.width
        let y = frame.origin.y + p.y.native * frame.size.height
        return CGRect(origin: CGPoint(x: x - 0.5, y: y - 0.5), size: CGSize(width: 1, height: 1))
    }
}
private enum PopoverBounds: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        if let next = nextValue() { value = next }
    }
}

private struct Popover<Content: View>: NSViewRepresentable {
    let visible: Binding<Bool>
    let rect: CGRect
    let edge: Edge
    let detachable: Bool
    let content: () -> Content

    final class Coordinator {
        weak var parent: NSWindow?
        var panel: DarlingPopover?
        var host: NSView?
        var refreshContent: ((Content, EnvironmentValues) -> Void)?
        var binding: Binding<Bool>?

        func end(clear: Bool) {
            guard let current = panel else { return }
            panel = nil
            parent = nil
            host = nil
            refreshContent = nil
            current.close()
            if clear, let binding, binding.wrappedValue { binding.wrappedValue = false }
            binding = nil
        }

        func update(_ window: NSWindow?, _ anchor: NSView, _ source: Popover,
                    _ env: EnvironmentValues, _ changed: Bool) {
            guard let window, source.visible.wrappedValue else {
                end(clear: window == nil)
                return
            }
            if window !== parent { end(clear: false) }
            binding = source.visible
            if let panel, let host {
                guard panel.isShown() != 0 else { end(clear: true); return }
                if changed {
                    refreshContent?(source.content(), env)
                    panel.showContent(host, anchor: anchor, rect: source.rect,
                                      arrowEdge: Int(source.edge.rawValue), detachable: source.detachable)
                }
                return
            }
            guard let popover = DarlingPopover() else { return }
            let dismiss = DismissAction { [weak self, weak popover] in
                guard let self, let popover, self.panel === popover else { return }
                self.end(clear: true)
            }
            func root(_ content: Content, _ environment: EnvironmentValues) -> some View {
                content.presentationSurface().transformEnvironment(\.self) { values in
                    values = environment
                    values[DismissKey.self] = dismiss
                }
            }
            let mounted = NSHostingView(rootView: root(source.content(), env))
            host = mounted
            panel = popover
            parent = window
            refreshContent = { [weak mounted] content, values in mounted?.rootView = root(content, values) }
            popover.showContent(mounted, anchor: anchor, rect: source.rect,
                                arrowEdge: Int(source.edge.rawValue), detachable: source.detachable)
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: NSViewRepresentableContext<Self>) -> DarlingPresentationAnchor {
        DarlingPresentationAnchor(frame: CGRect())
    }
    func updateNSView(_ view: DarlingPresentationAnchor, context: NSViewRepresentableContext<Self>) {
        let environment = context.environment
        view.configure { [weak view, weak coordinator = context.coordinator] window, changed in
            if let view { coordinator?.update(window, view, self, environment, changed) }
        }
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: DarlingPresentationAnchor,
                      context: NSViewRepresentableContext<Self>) -> CGSize? {
        CGSize(width: proposal.width?.native ?? 0, height: proposal.height?.native ?? 0)
    }
    static func dismantleNSView(_ view: DarlingPresentationAnchor, coordinator: Coordinator) {
        view.configure(nil)
        coordinator.end(clear: true)
    }
}

extension View {
    public func popoverCore<Content: View>(
        isPresented: Binding<Bool>, attachmentAnchor: PopoverAttachmentAnchor,
        arrowEdges: Edge.Set?, isDetachable: Bool, content: @escaping () -> Content
    ) -> some View {
        let edge = [Edge.top, .bottom, .leading, .trailing].first { arrowEdges?.contains($0) == true } ?? .top
        return anchorPreference(key: PopoverBounds.self, value: attachmentAnchor.source) { $0 }
            .overlayPreferenceValue(PopoverBounds.self) { anchor in
                GeometryReader { proxy in
                    let frame = anchor.map { proxy[$0] } ?? CGRect(origin: CGPoint(), size: proxy.size)
                    return Popover(visible: isPresented, rect: attachmentAnchor.position(in: frame),
                                   edge: edge, detachable: isDetachable, content: content)
                }
            }
    }
    public func popover<Content: View>(
        isPresented: Binding<Bool>, attachmentAnchor: PopoverAttachmentAnchor = .rect(.bounds),
        arrowEdge: Edge = .top, content: @escaping () -> Content
    ) -> some View {
        popoverCore(isPresented: isPresented, attachmentAnchor: attachmentAnchor,
                    arrowEdges: Edge.Set(rawValue: 1 << arrowEdge.rawValue),
                    isDetachable: false, content: content)
    }
}
