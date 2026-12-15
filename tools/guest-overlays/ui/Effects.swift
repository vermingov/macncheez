// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestDrawing
import SwiftUI

public protocol VisualEffect: Animatable, Sendable {}

public struct EmptyVisualEffect: VisualEffect {
    public typealias AnimatableData = EmptyAnimatableData
    public init() {}
}

private protocol AlphaEffect {
    var alpha: Double { get }
}

private struct Opacity<Base: VisualEffect>: VisualEffect, AlphaEffect {
    let base: Base
    var animatableData: Double
    var alpha: Double { ((base as? any AlphaEffect)?.alpha ?? 1) * animatableData }
}

extension VisualEffect {
    public func opacity(_ opacity: Double) -> some VisualEffect {
        Opacity(base: self, animatableData: opacity)
    }
}

// OpenSwiftUI supplies the geometry when evaluating the display list.
// Reading it here leaves the child's proposed size and layout intact.
private struct GeometryEffectModifier<Effect: VisualEffect>: RendererEffect {
    let resolve: @Sendable (EmptyVisualEffect, GeometryProxy) -> Effect
    typealias AnimatableData = EmptyAnimatableData
    func body(content: _ViewModifier_Content<Self>) -> Never {
        preconditionFailure("Geometry effects are evaluated by the renderer")
    }
    func effectValue(size: CGSize) -> DisplayList.Effect {
        guard let proxy = GeometryProxy.current,
              let value = resolve(EmptyVisualEffect(), proxy) as? any AlphaEffect else { return .identity }
        return .opacity(Float(value.alpha))
    }
}

extension View {
    public func visualEffect<Effect: VisualEffect>(
        _ effect: @escaping @Sendable (EmptyVisualEffect, GeometryProxy) -> Effect
    ) -> some View {
        modifier(GeometryEffectModifier(resolve: effect))
    }
}

@frozen public struct _TransformEffect: GeometryEffect {
    public typealias AnimatableData = EmptyAnimatableData
    public var transform: CGAffineTransform
    public init(transform: CGAffineTransform) { self.transform = transform }
    public func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(transform)
    }
    public func body(content: _ViewModifier_Content<Self>) -> Never {
        preconditionFailure("GeometryEffect is evaluated by the layout engine")
    }
}

extension View {
    public func transformEffect(_ transform: CGAffineTransform) -> some View {
        modifier(_TransformEffect(transform: transform))
    }
}
