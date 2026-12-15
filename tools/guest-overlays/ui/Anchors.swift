// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import OpenAttributeGraph
import SwiftUI

private struct Bounds: AnchorProtocol {
    static var defaultAnchor: CGRect { CGRect() }
    func prepare(geometry: AnchorGeometry) -> CGRect {
        var rect = CGRect(origin: CGPoint(), size: geometry.size)
        rect.convert(to: .global, transform: geometry.transform)
        return rect
    }
    static func valueIsEqual(lhs: CGRect, rhs: CGRect) -> Bool {
        lhs.origin.x == rhs.origin.x && lhs.origin.y == rhs.origin.y &&
        lhs.size.width == rhs.size.width && lhs.size.height == rhs.size.height
    }
    static func hashValue(_ value: CGRect, into hasher: inout Hasher) {
        hasher.combine(value.origin.x)
        hasher.combine(value.origin.y)
        hasher.combine(value.size.width)
        hasher.combine(value.size.height)
    }
}
extension Anchor.Source where Value == CGRect {
    public static var bounds: Self { Self(anchor: Bounds()) }
}

public struct _AnchorWritingModifier<A, K: PreferenceKey>: MultiViewModifier, PrimitiveViewModifier {
    let source: Anchor<A>.Source
    let transform: (Anchor<A>) -> K.Value
    public func body(content: _ViewModifier_Content<Self>) -> Never {
        preconditionFailure("Anchor writers are evaluated by the preference graph")
    }
    public static func _makeView(modifier: _GraphValue<Self>, inputs: _ViewInputs,
                                 body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs) -> _ViewOutputs {
        var child = inputs
        child.preferences.remove(K.self)
        var outputs = body(_Graph(), child)
        func writer() -> Attribute<K.Value> {
            let size = Attribute(Map(inputs.size) { $0.value })
            let geometry = AnchorGeometry(position: inputs.position, size: size, transform: inputs.transform)
            return Attribute(Map(modifier.value) { item in
                item.transform(item.source.prepare(geometry: geometry))
            })
        }
        outputs.preferences.makePreferenceWriter(inputs: inputs.preferences, key: K.self, value: writer())
        return outputs
    }
}

// makeSecondaryLayerView constructs the primary tree before its secondary
// layer. Retain the graph attribute, so changes propagate without a second
// layout pass or a state write from within the layout engine.
private final class PreferenceSource<K: PreferenceKey> {
    var attribute: Attribute<K.Value>?
    var value: K.Value {
        if let attribute { return attribute.value }
        return K.defaultValue
    }
}
private func layer<M, K: PreferenceKey, Content: View>(
    _ key: K.Type, modifier: _GraphValue<M>, inputs: _ViewInputs,
    body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs, behind: Bool,
    alignment: @escaping (M) -> Alignment, make: @escaping (M, K.Value) -> Content
) -> _ViewOutputs {
    let source = PreferenceSource<K>()
    let layer = Attribute(Map(modifier.value) { make($0, source.value) })
    let guide = Attribute(Map(modifier.value, alignment))
    return makeSecondaryLayerView(secondaryLayer: layer, alignment: guide, inputs: inputs, body: { graph, child in
        var reading = child
        reading.preferences.add(key)
        let primary = body(graph, reading)
        source.attribute = primary.preferences[key]
        return primary
    }, flipOrder: behind)
}

public struct _OverlayPreferenceModifier<K: PreferenceKey, Overlay: View>: MultiViewModifier, PrimitiveViewModifier {
    let alignment: Alignment
    let transform: (K.Value) -> Overlay
    public func body(content: _ViewModifier_Content<Self>) -> Never {
        preconditionFailure("Preference overlays are evaluated by the layout engine")
    }
    public static func _makeView(modifier: _GraphValue<Self>, inputs: _ViewInputs,
                                 body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs) -> _ViewOutputs {
        layer(K.self, modifier: modifier, inputs: inputs, body: body, behind: false,
              alignment: { $0.alignment }, make: { $0.transform($1) })
    }
}
public struct _BackgroundPreferenceModifier<K: PreferenceKey, Background: View>: MultiViewModifier, PrimitiveViewModifier {
    let alignment: Alignment
    let transform: (K.Value) -> Background
    public func body(content: _ViewModifier_Content<Self>) -> Never {
        preconditionFailure("Preference backgrounds are evaluated by the layout engine")
    }
    public static func _makeView(modifier: _GraphValue<Self>, inputs: _ViewInputs,
                                 body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs) -> _ViewOutputs {
        layer(K.self, modifier: modifier, inputs: inputs, body: body, behind: true,
              alignment: { $0.alignment }, make: { $0.transform($1) })
    }
}
extension View {
    public func anchorPreference<A, K: PreferenceKey>(key: K.Type, value: Anchor<A>.Source,
                                                     transform: @escaping (Anchor<A>) -> K.Value) -> some View {
        modifier(_AnchorWritingModifier<A, K>(source: value, transform: transform))
    }
    public func overlayPreferenceValue<K: PreferenceKey, V: View>(_ key: K.Type, alignment: Alignment = .center,
                                                                  _ transform: @escaping (K.Value) -> V) -> some View {
        modifier(_OverlayPreferenceModifier<K, V>(alignment: alignment, transform: transform))
    }
    public func backgroundPreferenceValue<K: PreferenceKey, V: View>(_ key: K.Type, alignment: Alignment = .center,
                                                                     _ transform: @escaping (K.Value) -> V) -> some View {
        modifier(_BackgroundPreferenceModifier<K, V>(alignment: alignment, transform: transform))
    }
}

// In the pinned base AnchorValueBox.convert applies localToSpace twice.
// Read the global value with an identity transform and then apply the
// reader's spaceToLocal transform, including for array and optional sources.
private protocol AnchorCollection {
    func localized(in transform: ViewTransform) -> Self
}
private func localValue<T>(_ value: T, in transform: ViewTransform) -> T {
    if var geometry = value as? any ViewTransformable {
        geometry.convert(from: .global, transform: transform)
        return geometry as! T
    }
    if let collection = value as? any AnchorCollection {
        return collection.localized(in: transform) as! T
    }
    return value
}
extension Array: AnchorCollection {
    fileprivate func localized(in transform: ViewTransform) -> Self {
        map { localValue($0, in: transform) }
    }
}
extension Optional: AnchorCollection {
    fileprivate func localized(in transform: ViewTransform) -> Self {
        map { localValue($0, in: transform) }
    }
}
extension GeometryProxy {
    public subscript<T>(anchor: Anchor<T>) -> T {
        localValue(anchor.convert(to: ViewTransform()), in: transform)
    }
}
