// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestPanels
import GuestToolbar
import SwiftUI

public struct ToolbarItemPlacement: Equatable, Sendable {
    private init() {}
    public static var primaryAction: Self { Self() }
}
public protocol ToolbarContent {
    associatedtype Body: ToolbarContent
    var body: Body { get }
}
extension Never: ToolbarContent {}

private protocol ToolbarGroup {
    var items: AnyView { get }
}
public struct ToolbarItemGroup<Content: View>: ToolbarContent, ToolbarGroup {
    public typealias Body = Never
    private let placement: ToolbarItemPlacement
    private let content: Content
    public init(placement: ToolbarItemPlacement, content: () -> Content) {
        self.placement = placement
        self.content = content()
    }
    public var body: Never { preconditionFailure("ToolbarItemGroup is primitive toolbar content") }
    fileprivate var items: AnyView {
        AnyView(Grid(horizontalSpacing: CGFloat(6)) { GridRow { content } })
    }
}
@resultBuilder public struct ToolbarContentBuilder {
    public static func buildBlock<C: ToolbarContent>(_ content: C) -> some ToolbarContent { content }
}
private func resolve<C: ToolbarContent>(_ content: C) -> AnyView {
    if let group = content as? any ToolbarGroup { return group.items }
    return resolve(content.body)
}

private struct ToolbarAnchor: NSViewRepresentable {
    let items: AnyView
    final class Coordinator {
        let toolbar = DarlingToolbar()!
        weak var owner: NSWindow?
        var host: NSHostingView<AnyView>?
        func update(_ window: NSWindow?, changed: Bool, items: AnyView, environment: EnvironmentValues) {
            guard let window else {
                toolbar.detach()
                owner = nil
                host = nil
                return
            }
            if !changed && owner === window { return }
            owner = window
            let root = AnyView(items.transformEnvironment(\.self) { $0 = environment })
            if let host { host.rootView = root }
            else { host = NSHostingView(rootView: root) }
            if let host { toolbar.attach(host, to: window) }
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: NSViewRepresentableContext<Self>) -> DarlingPresentationAnchor {
        DarlingPresentationAnchor(frame: CGRect())
    }
    func updateNSView(_ view: DarlingPresentationAnchor, context: NSViewRepresentableContext<Self>) {
        let env = context.environment
        view.configure { [weak coordinator = context.coordinator] window, changed in
            coordinator?.update(window, changed: changed, items: items, environment: env)
        }
    }
    static func dismantleNSView(_ view: DarlingPresentationAnchor, coordinator: Coordinator) {
        view.configure(nil)
        coordinator.toolbar.detach()
    }
}
extension View {
    public func toolbar<C: ToolbarContent>(@ToolbarContentBuilder content: () -> C) -> some View {
        overlay(ToolbarAnchor(items: resolve(content())), alignment: .center)
    }
}
