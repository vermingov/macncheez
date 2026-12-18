// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestCommands
import GuestPanels
import SwiftUI

// Match OpenSwiftUI's value, location, reset-value layout. State provides
// the graph location while the base FocusState._makeProperty is unfinished.
@frozen @propertyWrapper public struct FocusState<Value: Hashable>: DynamicProperty {
    @State @usableFromInline internal var value: Value
    @usableFromInline internal let resetValue: Value

    public init() where Value == Bool {
        _value = State(wrappedValue: false)
        resetValue = false
    }
    public init<T: Hashable>() where Value == T? {
        _value = State(wrappedValue: nil)
        resetValue = nil
    }
    public var wrappedValue: Value {
        get { value }
        nonmutating set { value = newValue }
    }
    @frozen @propertyWrapper public struct Binding {
        @usableFromInline internal let source: SwiftUI.Binding<Value>
        public var wrappedValue: Value {
            get { source.wrappedValue }
            nonmutating set { source.wrappedValue = newValue }
        }
        public var projectedValue: Self { self }
    }
    public var projectedValue: Binding { Binding(source: $value) }
}

private protocol EmptyFocus {
    static var emptyFocus: Self { get }
}
extension Optional: EmptyFocus {
    fileprivate static var emptyFocus: Self { nil }
}
extension Bool: EmptyFocus {
    fileprivate static var emptyFocus: Self { false }
}

private struct CommandScope: NSViewRepresentable {
    let content: AnyView
    var exit: (() -> Void)?
    var focusable: Bool?
    var focused: Bool?
    var changed: ((Bool) -> Void)?

    func makeNSView(context: NSViewRepresentableContext<Self>) -> DarlingCommandScope {
        let scope = DarlingCommandScope(frame: CGRect())
        let host = NSHostingView(rootView: content)
        scope.host = host
        scope.addSubview(host)
        return scope
    }
    func updateNSView(_ view: DarlingCommandScope, context: NSViewRepresentableContext<Self>) {
        let env = context.environment
        let host = view.host as! NSHostingView<AnyView>
        host.rootView = AnyView(content.transformEnvironment(\.self) { $0 = env })
        view.exitCommand = env.isEnabled ? exit : nil
        view.focusChanged = nil
        view.setFocusRingType(env.isFocusEffectEnabled ? 0 : 1)
        view.focusable = env.isEnabled && (focusable ?? (focused != nil))
        if !view.focusable { view.requestFocus(false) }
        else if let focused { view.requestFocus(focused) }
        view.focusChanged = changed
    }
    static func dismantleNSView(_ view: DarlingCommandScope, coordinator: ()) {
        view.exitCommand = nil
        view.requestFocus(false)
        view.focusChanged = nil
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: DarlingCommandScope,
                      context: NSViewRepresentableContext<Self>) -> CGSize? {
        let size = nsView.host?.intrinsicContentSize() ?? CGSize()
        return CGSize(width: proposal.width?.native ?? size.width, height: proposal.height?.native ?? size.height)
    }
}

extension View {
    private var commandScope: CommandScope {
        (self as? CommandScope) ?? CommandScope(content: AnyView(self))
    }
    public func onExitCommand(perform action: (() -> Void)?) -> some View {
        var scope = commandScope
        scope.exit = action
        return scope
    }
    public func focusable(_ isFocusable: Bool = true) -> some View {
        var scope = commandScope
        scope.focusable = isFocusable
        return scope
    }
    public func focused<Value: Hashable>(_ binding: FocusState<Value>.Binding, equals value: Value) -> some View {
        var scope = commandScope
        scope.focused = binding.wrappedValue == value
        scope.changed = { active in
            if active {
                binding.wrappedValue = value
            } else if binding.wrappedValue == value,
                      let empty = (Value.self as? any EmptyFocus.Type)?.emptyFocus as? Value {
                binding.wrappedValue = empty
            }
        }
        return scope
    }
}

private enum ActivationKey: EnvironmentKey {
    static var defaultValue: Bool? { nil }
}
extension EnvironmentValues {
    fileprivate var windowActivation: Bool? {
        get { self[ActivationKey.self] }
        set { self[ActivationKey.self] = newValue }
    }
}

package final class ActivationHost: NSHostingView<AnyView> {
    var policy: Bool?
    package override func acceptsFirstMouse(_ event: Any?) -> Int8 {
        if let policy { return policy ? 1 : 0 }
        return super.acceptsFirstMouse(event)
    }
    package override func layout() {
        super.layout()
        // The window asks the hit view about its activation click. Some
        // OpenSwiftUI configurations hit the backing graphics view instead.
        func update(_ parent: NSView) {
            for index in 0..<childCount(parent) {
                let child = childAt(parent, index)
                if let target = child as? any AcceptsFirstMouseCustomizing {
                    target.customAcceptsFirstMouse = policy
                } else {
                    update(child)
                }
            }
        }
        update(self)
    }
}

private struct WindowActivation: NSViewRepresentable {
    let content: AnyView
    let value: Bool?
    func makeNSView(context: NSViewRepresentableContext<Self>) -> ActivationHost {
        ActivationHost(rootView: content)
    }
    func updateNSView(_ host: ActivationHost, context: NSViewRepresentableContext<Self>) {
        var env = context.environment
        if env.windowActivation == nil { env.windowActivation = value }
        host.policy = env.windowActivation
        host.rootView = AnyView(content.transformEnvironment(\.self) { $0 = env })
    }
}
extension View {
    public func allowsWindowActivationEvents(_ value: Bool?) -> some View {
        WindowActivation(content: AnyView(self), value: value)
    }
    public func staticAllowsWindowActivationEvents() -> some View {
        allowsWindowActivationEvents(true)
    }
}

private enum FocusEffectsKey: EnvironmentKey {
    static var defaultValue: Bool { true }
}

extension EnvironmentValues {
    public var isFocusEffectEnabled: Bool {
        get { self[FocusEffectsKey.self] }
        set { self[FocusEffectsKey.self] = newValue }
    }
}

extension View {
    public func focusEffectDisabled(_ disabled: Bool = true) -> some View {
        transformEnvironment(\.isFocusEffectEnabled) { enabled in
            if disabled { enabled = false }
        }
    }
}
