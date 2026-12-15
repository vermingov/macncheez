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
                body.transformEnvironment(\.self) { values in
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
