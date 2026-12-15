// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI

private func scaled<V: VectorArithmetic>(_ value: V, by factor: Double) -> V {
    var copy = value
    copy.scale(by: factor)
    return copy
}

extension Spring {
    @_silgen_name("$s7SwiftUI6SpringV5value9fromValue02toF015initialVelocity4timexx_xxSdtAA10AnimatableRzlF")
    public func value<V: Animatable>(fromValue: V, toValue: V, initialVelocity: V, time: Double) -> V {
        var result = fromValue
        let delta = toValue.animatableData - fromValue.animatableData
        result.animatableData += value(target: delta, initialVelocity: initialVelocity.animatableData, time: time)
        return result
    }
}

// A track is a sequential list of segments. A timeline runs tracks in
// parallel and applies the results to the root in declaration order.
public protocol KeyframeTrackContent<Value> {
    associatedtype Value: Animatable
    associatedtype Body: KeyframeTrackContent<Value>
    @KeyframeTrackContentBuilder<Value> var body: Body { get }
}
public protocol Keyframes<Value> {
    associatedtype Value
    associatedtype Body: Keyframes<Value>
    @KeyframesBuilder<Value> var body: Body { get }
}

private struct Segment<V: Animatable> {
    enum Shape {
        case move
        case linear(UnitCurve)
        case cubic(V?, V?)
        case spring(Spring, V?)
    }
    let target: V
    let duration: Double
    let shape: Shape
}

private protocol Segments<Value>: KeyframeTrackContent where Body == Self {
    var segments: [Segment<Value>] { get }
}
extension KeyframeTrackContent where Body == Self {
    public var body: Self { self }
}
private func flatten<C: KeyframeTrackContent>(_ content: C) -> [Segment<C.Value>] {
    if let primitive = content as? any Segments<C.Value> { return primitive.segments }
    return flatten(content.body)
}

public struct MoveKeyframe<Value: Animatable>: KeyframeTrackContent, Segments {
    public typealias Body = Self
    fileprivate let segments: [Segment<Value>]
    public init(_ to: Value) {
        segments = [Segment(target: to, duration: 0, shape: .move)]
    }
}
public struct LinearKeyframe<Value: Animatable>: KeyframeTrackContent, Segments {
    public typealias Body = Self
    fileprivate let segments: [Segment<Value>]
    public init(_ to: Value, duration: Double, timingCurve: UnitCurve = .linear) {
        segments = [Segment(target: to, duration: max(0, duration), shape: .linear(timingCurve))]
    }
}
public struct CubicKeyframe<Value: Animatable>: KeyframeTrackContent, Segments {
    public typealias Body = Self
    fileprivate let segments: [Segment<Value>]
    public init(_ to: Value, duration: Double, startVelocity: Value? = nil, endVelocity: Value? = nil) {
        segments = [Segment(target: to, duration: max(0, duration), shape: .cubic(startVelocity, endVelocity))]
    }
}
public struct SpringKeyframe<Value: Animatable>: KeyframeTrackContent, Segments {
    public typealias Body = Self
    fileprivate let segments: [Segment<Value>]
    public init(_ to: Value, duration: Double? = nil, spring: Spring = Spring(duration: 0.5, bounce: 0),
                startVelocity: Value? = nil) {
        segments = [Segment(target: to, duration: max(0, duration ?? spring.settlingDuration),
                            shape: .spring(spring, startVelocity))]
    }
}

private struct SequenceContent<Value: Animatable>: Segments {
    typealias Body = Self
    let segments: [Segment<Value>]
}

@resultBuilder
public struct KeyframeTrackContentBuilder<Value: Animatable> {
    public struct Conditional<ConditionalValue, First: KeyframeTrackContent, Second: KeyframeTrackContent>: KeyframeTrackContent, Segments
        where ConditionalValue == First.Value, First.Value == Second.Value {
        public typealias Value = ConditionalValue
        public typealias Body = Self
        fileprivate let segments: [Segment<ConditionalValue>]
    }
    public static func buildExpression<C: KeyframeTrackContent<Value>>(_ content: C) -> C { content }
    public static func buildPartialBlock<C: KeyframeTrackContent<Value>>(first: C) -> C { first }
    public static func buildPartialBlock<A: KeyframeTrackContent<Value>, B: KeyframeTrackContent<Value>>(
        accumulated: A, next: B
    ) -> some KeyframeTrackContent<Value> {
        SequenceContent(segments: flatten(accumulated) + flatten(next))
    }
    public static func buildEither<A: KeyframeTrackContent<Value>, B: KeyframeTrackContent<Value>>(
        first: A
    ) -> Conditional<Value, A, B> { Conditional(segments: flatten(first)) }
    public static func buildEither<A: KeyframeTrackContent<Value>, B: KeyframeTrackContent<Value>>(
        second: B
    ) -> Conditional<Value, A, B> { Conditional(segments: flatten(second)) }
    public static func buildArray<C: KeyframeTrackContent<Value>>(_ items: [C]) -> some KeyframeTrackContent<Value> {
        SequenceContent(segments: items.flatMap(flatten))
    }
    public static func buildBlock() -> some KeyframeTrackContent<Value> { SequenceContent<Value>(segments: []) }
}

private struct Span<V: Animatable> {
    typealias Data = V.AnimatableData
    let from: V
    let segment: Segment<V>
    let start: Double
    let incoming: Data
    let outgoing: Data
    var end: Double { start + segment.duration }

    // Return the sampled position and its derivative in units per second.
    func sample(_ elapsed: Double) -> (V, Data) {
        let duration = segment.duration
        guard duration > 0 else { return (segment.target, .zero) }
        let t = elapsed / duration
        let origin = from.animatableData
        let delta = segment.target.animatableData - origin
        var position = from
        let speed: Data
        switch segment.shape {
        case .move:
            return (segment.target, .zero)
        case let .linear(curve):
            position.animatableData = origin + scaled(delta, by: curve.value(at: t))
            speed = scaled(delta, by: curve.velocity(at: t) / duration)
        case .cubic:
            // Cubic Hermite form with endpoint derivatives specified per second.
            let t2 = t * t, t3 = t2 * t
            let offset = scaled(delta, by: 3 * t2 - 2 * t3)
            let left = scaled(incoming, by: (t3 - 2 * t2 + t) * duration)
            let right = scaled(outgoing, by: (t3 - t2) * duration)
            position.animatableData = origin + offset + left + right
            speed = scaled(delta, by: 6 * (t - t2) / duration)
                + scaled(incoming, by: 3 * t2 - 4 * t + 1)
                + scaled(outgoing, by: 3 * t2 - 2 * t)
        case let .spring(spring, _):
            position.animatableData = origin + spring.value(target: delta, initialVelocity: incoming, time: elapsed)
            speed = spring.velocity(target: delta, initialVelocity: incoming, time: elapsed)
        }
        return (position, speed)
    }

    static func compile(_ items: [Segment<V>], from initial: V, velocity: Data) -> [Self] {
        var spans: [Self] = []
        var from = initial, speed = velocity, time = 0.0
        for (index, item) in items.enumerated() {
            var incoming = speed, outgoing = Data.zero
            switch item.shape {
            case let .spring(_, initial):
                incoming = initial?.animatableData ?? speed
            case let .cubic(first, last):
                incoming = first?.animatableData ?? speed
                if let last {
                    outgoing = last.animatableData
                } else if index + 1 < items.count && items[index + 1].duration > 0 {
                    let next = items[index + 1]
                    let target = next.target.animatableData
                    switch next.shape {
                    case .cubic(let explicit, _):
                        // The Catmull-Rom tangent crosses both adjacent spans.
                        outgoing = explicit?.animatableData ?? scaled(target - from.animatableData,
                            by: 1 / (item.duration + next.duration))
                    case .linear(let curve):
                        outgoing = scaled(target - item.target.animatableData,
                                          by: curve.velocity(at: 0) / next.duration)
                    case .spring(_, let initial):
                        outgoing = initial?.animatableData ?? .zero
                    case .move: break
                    }
                }
            default: break
            }
            let span = Self(from: from, segment: item, start: time, incoming: incoming, outgoing: outgoing)
            spans.append(span)
            speed = span.sample(item.duration).1
            if !speed.magnitudeSquared.isFinite { speed = .zero }
            from = item.target
            time = span.end
        }
        return spans
    }
}

// Keep velocities per writable key path so a new trigger can continue a
// partially completed animation even when the root isn't itself Animatable.
typealias Velocities<Root> = [PartialKeyPath<Root>: Any]
private struct Track<Root> {
    let duration: Double
    let apply: (Double, inout Root, inout Velocities<Root>) -> Void
}
private protocol Tracks<Value>: Keyframes where Body == Self {
    func tracks(from: Value, velocity: Velocities<Value>) -> [Track<Value>]
}
extension Keyframes where Body == Self {
    public var body: Self { self }
}
private func compile<C: Keyframes>(_ content: C, from: C.Value, velocity: Velocities<C.Value>) -> [Track<C.Value>] {
    if let primitive = content as? any Tracks<C.Value> {
        return primitive.tracks(from: from, velocity: velocity)
    }
    return compile(content.body, from: from, velocity: velocity)
}

public struct KeyframeTrack<Root, Field, Content: KeyframeTrackContent>: Keyframes, Tracks
    where Field == Content.Value {
    public typealias Body = Self
    public typealias Value = Root
    private let path: WritableKeyPath<Root, Field>
    private let content: Content
    public init(_ keyPath: WritableKeyPath<Root, Field>, @KeyframeTrackContentBuilder<Field> content: () -> Content) {
        path = keyPath
        self.content = content()
    }
    public init(@KeyframeTrackContentBuilder<Field> content: () -> Content) where Root == Field {
        self.init(\.self, content: content)
    }
    fileprivate func tracks(from: Root, velocity: Velocities<Root>) -> [Track<Root>] {
        let v = velocity[path] as? Field.AnimatableData ?? .zero
        let spans = Span.compile(flatten(content), from: from[keyPath: path], velocity: v)
        guard let last = spans.last else { return [] }
        return [Track(duration: last.end) { time, root, velocities in
            if let span = spans.first(where: { $0.end > time }) {
                let (value, speed) = span.sample(time - span.start)
                root[keyPath: path] = value
                velocities[path] = speed
            } else {
                root[keyPath: path] = last.segment.target
                velocities[path] = nil
            }
        }]
    }
}

private struct Parallel<A: Keyframes, B: Keyframes>: Tracks where A.Value == B.Value {
    typealias Value = A.Value
    typealias Body = Self
    let first: A
    let second: B
    func tracks(from: Value, velocity: Velocities<Value>) -> [Track<Value>] {
        compile(first, from: from, velocity: velocity) + compile(second, from: from, velocity: velocity)
    }
}

@resultBuilder
public struct KeyframesBuilder<Value> {
    public static func buildExpression<C: Keyframes<Value>>(_ content: C) -> C { content }
    public static func buildPartialBlock<C: Keyframes<Value>>(first: C) -> C { first }
    public static func buildPartialBlock<A: Keyframes<Value>, B: Keyframes<Value>>(
        accumulated: A, next: B
    ) -> some Keyframes<Value> { Parallel(first: accumulated, second: next) }
    public static func buildFinalResult<C: Keyframes<Value>>(_ result: C) -> C { result }
}
extension KeyframesBuilder {
    public static func buildExpression<C: KeyframeTrackContent<Value>>(_ content: C) -> C { content }
    public static func buildPartialBlock<C: KeyframeTrackContent<Value>>(first: C) -> C { first }
    public static func buildPartialBlock<A: KeyframeTrackContent<Value>, B: KeyframeTrackContent<Value>>(
        accumulated: A, next: B
    ) -> some KeyframeTrackContent<Value> {
        KeyframeTrackContentBuilder<Value>.buildPartialBlock(accumulated: accumulated, next: next)
    }
    public static func buildEither<A: KeyframeTrackContent<Value>, B: KeyframeTrackContent<Value>>(
        first: A
    ) -> KeyframeTrackContentBuilder<Value>.Conditional<Value, A, B> {
        KeyframeTrackContentBuilder<Value>.buildEither(first: first)
    }
    public static func buildEither<A: KeyframeTrackContent<Value>, B: KeyframeTrackContent<Value>>(
        second: B
    ) -> KeyframeTrackContentBuilder<Value>.Conditional<Value, A, B> {
        KeyframeTrackContentBuilder<Value>.buildEither(second: second)
    }
    public static func buildFinalResult<C: KeyframeTrackContent<Value>>(_ result: C) -> KeyframeTrack<Value, Value, C> {
        KeyframeTrack(\.self) { result }
    }
}

public struct KeyframeTimeline<Value> {
    private let initial: Value
    private let tracks: [Track<Value>]
    public let duration: Double
    public init<C: Keyframes<Value>>(initialValue: Value, @KeyframesBuilder<Value> content: () -> C) {
        self.init(initialValue, path: content(), velocity: [:])
    }
    init<C: Keyframes<Value>>(_ initial: Value, path: C, velocity: Velocities<Value>) {
        self.initial = initial
        tracks = compile(path, from: initial, velocity: velocity)
        duration = tracks.map(\.duration).max() ?? 0
    }
    func sample(_ time: Double) -> (Value, Velocities<Value>) {
        var result = initial
        var velocity: Velocities<Value> = [:]
        for track in tracks { track.apply(max(0, time), &result, &velocity) }
        return (result, velocity)
    }
    public func value(time: Double) -> Value { sample(time).0 }
    public func value(progress: Double) -> Value { value(time: duration * min(1, max(0, progress))) }
}
