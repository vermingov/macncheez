// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestPanels
import GuestPointerTest
import SwiftUI
import UIAdditions

private struct Region: NSViewRepresentable {
    let source: NSView
    func makeNSView(context: NSViewRepresentableContext<Self>) -> NSView { source }
    func updateNSView(_ view: NSView, context: NSViewRepresentableContext<Self>) {}
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSView,
                      context: NSViewRepresentableContext<Self>) -> CGSize? {
        CGSize(width: 80, height: 40)
    }
}

private final class Samples {
    var values: [CGPoint] = []
    var ends = 0
    func record(_ phase: HoverPhase) {
        switch phase {
        case .active(let point): values.append(point)
        case .ended: ends += 1
        }
    }
}

@main struct CheckPointer {
    static func main() {
        initializeApp()
        let source = NSView(frame: CGRect())
        var inside: [Bool] = []
        let local = Samples(), named = Samples(), global = Samples()
        let region = Region(source: source)
            .pointerStyle(.link)
            .onHover { inside.append($0) }
            .onContinuousHover(perform: local.record)
            .onContinuousHover(coordinateSpace: .named("container"), perform: named.record)
            .onContinuousHover(coordinateSpace: .global, perform: global.record)
            .frame(minWidth: CGFloat(200), idealWidth: nil, maxWidth: CGFloat(200),
                   minHeight: CGFloat(100), idealHeight: nil, maxHeight: CGFloat(100), alignment: .center)
            .coordinateSpace(.named("container"))
        let host = NSHostingView(rootView: region)
        host.frame = CGRect(origin: CGPoint(), size: CGSize(width: 200, height: 100))
        let window = attachPanel(host)
        defer { withExtendedLifetime(window) {} }
        host.layout()
        window.resetCursorRects()
        let bounds = host.convert(source.bounds, from: source)
        precondition(bounds.origin.x == 60 && bounds.origin.y == 30)
        let first = CGPoint(x: 2, y: 7), second = CGPoint(x: 18, y: 12)
        precondition(checkTracking(host, 0, first) == 1)
        precondition(checkTracking(host, 1, first) == 4)
        precondition(checkTracking(host, 2, first) == 3)
        precondition(checkTracking(host, 2, second) == 3)
        precondition(checkTracking(host, 3, second) == 4)
        precondition(checkTracking(host, 2, CGPoint(x: 81, y: 8)) == 3)
        precondition(inside == [true, false])
        precondition(local.values.count == 2 && named.values.count == 2 && global.values.count == 2)
        precondition(local.values[0].x == 2 && local.values[1].y == 12)
        precondition(named.values[0].x == 62 && named.values[1].y == 42)
        precondition(global.values[1].x == 78 && global.values[0].y == 37)
        precondition(local.ends == 1 && global.ends == 1 && named.ends == 1)
        print("SwiftUI pointer cursor rect, pass-through hit testing and local, named and global hover passed")
    }
}
