// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestPanels
import SwiftUI

// Store equality independently of the concrete trigger type. The public
// animator has three generic parameters and accepts any Equatable trigger.
private struct Trigger {
    let value: Any
    let matches: (Any) -> Bool
    init<T: Equatable>(_ trigger: T) {
        value = trigger
        matches = { ($0 as? T) == trigger }
    }
}

public struct KeyframeAnimator<Value, KeyframePath: Keyframes<Value>, Content: View>: View {
    private let initial: Value
    private let trigger: Trigger
    private let content: (Value) -> Content
    private let path: (Value) -> KeyframePath

    public init<T: Equatable>(initialValue: Value, trigger: T,
                              content: @escaping (Value) -> Content,
                              @KeyframesBuilder<Value> keyframes: @escaping (Value) -> KeyframePath) {
        initial = initialValue
        self.trigger = Trigger(trigger)
        self.content = content
        path = keyframes
    }

    public var body: some View {
        Playback(initial: initial, trigger: trigger, content: content, path: path)
    }
}

extension View {
    public func keyframeAnimator<Value, Trigger: Equatable, Content: View, Path: Keyframes<Value>>(
        initialValue: Value, trigger: Trigger,
        content: @escaping @Sendable (PlaceholderContentView<Self>, Value) -> Content,
        @KeyframesBuilder<Value> keyframes: @escaping (Value) -> Path
    ) -> some View {
        KeyframeAnimator(initialValue: initialValue, trigger: trigger, content: { value in
            self.modifier(PlaceholderContentView<Self>.withPlaceholderContent { source in
                content(source, value)
            })
        }, keyframes: keyframes)
    }
}

private struct Playback<Value, Path: Keyframes<Value>, Content: View>: NSViewRepresentable {
    let initial: Value
    let trigger: Trigger
    let content: (Value) -> Content
    let path: (Value) -> Path

    final class Coordinator {
        var current: Value
        var trigger: Trigger
        var content: (Value) -> Content
        var timeline: KeyframeTimeline<Value>?
        var started = 0.0
        var timer: NSTimer?

        init(_ view: Playback) {
            current = view.initial
            trigger = view.trigger
            content = view.content
        }

        func advance(_ now: Double) -> Velocities<Value> {
            guard let timeline else { return [:] }
            let elapsed = max(0, now - started)
            let (value, velocity) = timeline.sample(elapsed)
            current = value
            if elapsed >= timeline.duration { stop() }
            return velocity
        }
        func stop() {
            timer?.invalidate()
            timer = nil
            timeline = nil
        }
        func refresh(_ view: Playback, host: NSHostingView<Content>) {
            content = view.content
            let now = CACurrentMediaTime()
            let velocity = advance(now)
            if !trigger.matches(view.trigger.value) {
                trigger = view.trigger
                started = now
                timeline = KeyframeTimeline(current, path: view.path(current), velocity: velocity)
                _ = advance(now)
                if timeline != nil && timer == nil {
                    timer = startAnimationTimer { [weak self, weak host] time in
                        guard let self, let host else { return false }
                        _ = self.advance(time)
                        host.rootView = self.content(self.current)
                        host.layout()
                        return self.timeline != nil
                    }
                }
            }
            host.rootView = content(current)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: NSViewRepresentableContext<Self>) -> NSHostingView<Content> {
        NSHostingView(rootView: content(context.coordinator.current))
    }
    func updateNSView(_ host: NSHostingView<Content>, context: NSViewRepresentableContext<Self>) {
        context.coordinator.refresh(self, host: host)
    }
    static func dismantleNSView(_ host: NSHostingView<Content>, coordinator: Coordinator) {
        coordinator.stop()
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSHostingView<Content>,
                      context: NSViewRepresentableContext<Self>) -> CGSize? {
        let size = nsView.intrinsicContentSize()
        return CGSize(width: proposal.width?.native ?? max(0, size.width),
                      height: proposal.height?.native ?? max(0, size.height))
    }
}
