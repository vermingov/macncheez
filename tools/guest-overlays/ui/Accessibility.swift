// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestAccessibility
import GuestPanels
import GuestPreferences
import SwiftUI

public struct AccessibilityTraits: OptionSet, Sendable {
    public let rawValue: UInt64
    public init(rawValue: UInt64) { self.rawValue = rawValue }
    public static var isSelected: Self { Self(rawValue: 1) }
    public static var isHeader: Self { Self(rawValue: 2) }
}
public enum AccessibilityAdjustmentDirection: Equatable, Sendable {
    case increment, decrement
}

public struct AccessibilityAttachmentModifier: ViewModifier {
    fileprivate var label: Text?
    fileprivate var hint: Text?
    fileprivate var value: Text?
    fileprivate var identifier: String?
    fileprivate var focus: AccessibilityFocusState<Bool>.Binding?
    fileprivate var focused = false
    fileprivate var hidden = false
    fileprivate var traits: AccessibilityTraits = []
    fileprivate var adjustment: ((AccessibilityAdjustmentDirection) -> Void)?

    public func body(content: _ViewModifier_Content<Self>) -> some View {
        content.overlay(AccessibilitySurface(attributes: self), alignment: .center)
    }
}

private struct AccessibilitySurface: NSViewRepresentable {
    let attributes: AccessibilityAttachmentModifier

    func makeNSView(context: NSViewRepresentableContext<Self>) -> DarlingAccessibilitySurface {
        DarlingAccessibilitySurface(frame: CGRect())
    }
    func updateNSView(_ view: DarlingAccessibilitySurface, context: NSViewRepresentableContext<Self>) {
        let env = context.environment
        view.accessibilityLabel = attributes.label.map { preferenceString($0._resolveText(in: env)) }
        view.accessibilityHelp = attributes.hint.map { preferenceString($0._resolveText(in: env)) }
        view.accessibilityValue = attributes.value.map { preferenceString($0._resolveText(in: env)) }
        view.accessibilityIdentifier = attributes.identifier.map { preferenceString($0) }
        view.heading = attributes.traits.contains(.isHeader) ? 1 : 0
        view.accessibilitySelected = attributes.traits.contains(.isSelected) ? 1 : 0
        view.accessibilityEnabled = env.isEnabled ? 1 : 0
        view.accessibilityElement = attributes.hidden ? 0 : 1
        view.focusChanged = nil
        view.accessibilityFocused = attributes.focused && !attributes.hidden && env.isEnabled ? 1 : 0
        if let state = attributes.focus {
            view.focusChanged = { state.wrappedValue = $0 }
        }
        if let action = attributes.adjustment {
            view.adjustment = { action($0 ? .increment : .decrement) }
        } else {
            view.adjustment = nil
        }
    }
    static func dismantleNSView(_ view: DarlingAccessibilitySurface, coordinator: ()) {
        view.adjustment = nil
        view.accessibilityFocused = 0
        view.focusChanged = nil
        view.accessibilityElement = 0
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: DarlingAccessibilitySurface,
                      context: NSViewRepresentableContext<Self>) -> CGSize? {
        CGSize(width: proposal.width?.native ?? 0, height: proposal.height?.native ?? 0)
    }
}

private func localized(_ key: LocalizedStringKey) -> Text {
    Text(key, tableName: nil, bundle: nil, comment: nil)
}

extension View {
    public func accessibilityLabel(_ label: Text) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        modifier(AccessibilityAttachmentModifier(label: label))
    }
    public func accessibilityLabel(_ label: LocalizedStringKey) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        accessibilityLabel(localized(label))
    }
    public func accessibilityLabel<S: StringProtocol>(_ label: S) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        accessibilityLabel(Text(verbatim: String(label)))
    }
    public func accessibilityHint(_ hint: Text) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        modifier(AccessibilityAttachmentModifier(hint: hint))
    }
    public func accessibilityHint(_ hint: LocalizedStringKey) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        accessibilityHint(localized(hint))
    }
    public func accessibilityHint<S: StringProtocol>(_ hint: S) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        accessibilityHint(Text(verbatim: String(hint)))
    }
    public func accessibilityValue(_ value: Text) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        modifier(AccessibilityAttachmentModifier(value: value))
    }
    public func accessibilityValue(_ value: LocalizedStringKey) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        accessibilityValue(localized(value))
    }
    public func accessibilityValue<S: StringProtocol>(_ value: S) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        accessibilityValue(Text(verbatim: String(value)))
    }
    public func accessibilityAddTraits(_ traits: AccessibilityTraits) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        modifier(AccessibilityAttachmentModifier(traits: traits))
    }
    public func accessibilityHidden(_ hidden: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        modifier(AccessibilityAttachmentModifier(hidden: hidden))
    }
    public func accessibilityIdentifier(_ identifier: String) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        modifier(AccessibilityAttachmentModifier(identifier: identifier))
    }
    public func accessibilityAdjustableAction(_ action: @escaping (AccessibilityAdjustmentDirection) -> Void)
        -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        modifier(AccessibilityAttachmentModifier(adjustment: action))
    }
}

// Chained attributes belong to a single native element. Copy the value
// so differently decorated siblings can share a base view.
extension ModifiedContent where Modifier == AccessibilityAttachmentModifier {
    private func updating(_ update: (inout Modifier) -> Void) -> Self {
        var copy = self
        update(&copy.modifier)
        return copy
    }
    public func accessibilityLabel(_ label: Text) -> Self { updating { $0.label = label } }
    public func accessibilityLabel(_ label: LocalizedStringKey) -> Self { accessibilityLabel(localized(label)) }
    public func accessibilityLabel<S: StringProtocol>(_ label: S) -> Self {
        accessibilityLabel(Text(verbatim: String(label)))
    }
    public func accessibilityHint(_ hint: Text, isEnabled: Bool) -> Self {
        isEnabled ? accessibilityHint(hint) : self
    }
    public func accessibilityHint(_ hint: Text) -> Self { updating { $0.hint = hint } }
    public func accessibilityHint(_ hint: LocalizedStringKey) -> Self { accessibilityHint(localized(hint)) }
    public func accessibilityHint<S: StringProtocol>(_ hint: S) -> Self {
        accessibilityHint(Text(verbatim: String(hint)))
    }
    public func accessibilityValue(_ value: Text) -> Self { updating { $0.value = value } }
    public func accessibilityValue(_ value: LocalizedStringKey) -> Self { accessibilityValue(localized(value)) }
    public func accessibilityValue<S: StringProtocol>(_ value: S) -> Self {
        accessibilityValue(Text(verbatim: String(value)))
    }
    public func accessibilityAddTraits(_ traits: AccessibilityTraits) -> Self {
        updating { $0.traits.formUnion(traits) }
    }
    public func accessibilityHidden(_ hidden: Bool) -> Self { updating { $0.hidden = hidden } }
    public func accessibilityIdentifier(_ identifier: String) -> Self { updating { $0.identifier = identifier } }
    public func accessibilityAdjustableAction(_ action: @escaping (AccessibilityAdjustmentDirection) -> Void) -> Self {
        updating { $0.adjustment = action }
    }
}

extension Text {
    @_silgen_name("$s7SwiftUI4TextV18accessibilityLabelyAcA18LocalizedStringKeyVF")
    public func accessibilityLabel(_ label: LocalizedStringKey) -> Text {
        let attributes = AccessibilityTextAttributes(contentType: nil, headingLevel: nil,
                                                     durationTimeMMSS: nil, label: localized(label))
        return modified(with: .anyTextModifier(AccessibilityTextModifier(attributes)))
    }
}

@propertyWrapper public struct AccessibilityFocusState<Value: Hashable>: DynamicProperty {
    @State private var value: Value

    public init() where Value == Bool {
        _value = State(wrappedValue: false)
    }
    public var wrappedValue: Value {
        get { value }
        nonmutating set { value = newValue }
    }
    @propertyWrapper public struct Binding {
        fileprivate let source: SwiftUI.Binding<Value>
        public var wrappedValue: Value {
            get { source.wrappedValue }
            nonmutating set { source.wrappedValue = newValue }
        }
        public var projectedValue: Self { self }
    }
    public var projectedValue: Binding { Binding(source: $value) }
}

private protocol FocusAttachment {
    func focused(_ state: AccessibilityFocusState<Bool>.Binding) -> Self
}
extension ModifiedContent: FocusAttachment where Content: View, Modifier == AccessibilityAttachmentModifier {
    fileprivate func focused(_ state: AccessibilityFocusState<Bool>.Binding) -> Self {
        updating {
            $0.focus = state
            $0.focused = state.wrappedValue
        }
    }
}
extension View {
    public func accessibilityFocused(_ state: AccessibilityFocusState<Bool>.Binding) -> some View {
        // Keep the concrete child and its accessibility node alive during a
        // change of focus. Only add a target if the view has no attachment.
        let attached = (self as? any FocusAttachment)?.focused(state) as? Self
        let target = attached == nil
            ? AccessibilitySurface(attributes: .init(focus: state, focused: state.wrappedValue))
            : nil
        return (attached ?? self).overlay(target, alignment: .center)
    }
}
