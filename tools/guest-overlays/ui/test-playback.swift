// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestPanels
import GuestPlaybackTest
import SwiftUI
import UIAdditions

private struct Marker: NSViewRepresentable {
    static var positions: [Double] = []
    let x: Double
    func makeNSView(context: NSViewRepresentableContext<Self>) -> NSView { NSView(frame: CGRect()) }
    func updateNSView(_ view: NSView, context: NSViewRepresentableContext<Self>) {
        Self.positions.append(x)
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSView,
                      context: NSViewRepresentableContext<Self>) -> CGSize? {
        CGSize(width: 20, height: 20)
    }
}

private final class Fixture {
    var starts: [Double] = []
    func animator(_ trigger: Int) -> some View {
        KeyframeAnimator(initialValue: 0.0, trigger: trigger) { Marker(x: $0) } keyframes: { current in
            let target = self.destination(trigger, from: current)
            CubicKeyframe(target, duration: 0.4)
        }
    }
    func destination(_ trigger: Int, from value: Double) -> Double {
        starts.append(value)
        return Double(trigger) * 100
    }
}

private func modifierView(_ trigger: Bool) -> some View {
    Marker(x: -1).keyframeAnimator(initialValue: 1.0, trigger: trigger) { source, value in
        TupleView((source, Marker(x: value)))
    } keyframes: { _ in
        LinearKeyframe(3.0, duration: 0.2)
    }
}

private func checkModifier() {
    Marker.positions = []
    let host = NSHostingView(rootView: modifierView(false))
    host.frame = CGRect(origin: CGPoint(), size: CGSize(width: 140, height: 100))
    let window = attachPanel(host)
    defer { withExtendedLifetime(window) {} }
    host.layout()
    precondition(Marker.positions.contains(-1) && Marker.positions.contains(1))
    host.rootView = modifierView(true)
    host.layout()
    playFrames(0.35)
    precondition(Marker.positions.contains { $0 > 1 && $0 < 3 })
    precondition(Marker.positions.contains(3))
    print("Keyframe modifier kept the source view and rendered the animated content")
}

@main struct CheckPlayback {
    static func main() {
        initializeApp()
        checkModifier()
        let fixture = Fixture()
        let host = NSHostingView(rootView: fixture.animator(0))
        host.frame = CGRect(origin: CGPoint(), size: CGSize(width: 160, height: 80))
        let window = attachPanel(host)
        defer { withExtendedLifetime(window) {} }
        host.layout()
        precondition(fixture.starts.isEmpty && Marker.positions.last == 0)
        host.rootView = fixture.animator(1)
        host.layout()
        playFrames(0.12)
        precondition(fixture.starts == [0] && Marker.positions.contains { $0 > 0 && $0 < 100 })
        host.rootView = fixture.animator(2)
        host.layout()
        playFrames(0.55)
        precondition(fixture.starts.count == 2 && fixture.starts[1] > 0 && fixture.starts[1] < 100)
        precondition(Marker.positions.last == 200)
        host.rootView = fixture.animator(2)
        host.layout()
        playFrames(0.05)
        precondition(fixture.starts.count == 2 && Marker.positions.last == 200)
        print("Mounted SwiftUI animator rendered intermediate values, retargeted in flight and held its endpoint")
    }
}
