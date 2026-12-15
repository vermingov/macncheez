// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestDrawing
import GuestEffectTest
import GuestPanels
import SwiftUI
import UIAdditions

private struct Region: NSViewRepresentable {
    let source: NSView
    func makeNSView(context: NSViewRepresentableContext<Self>) -> NSView { source }
    func updateNSView(_ view: NSView, context: NSViewRepresentableContext<Self>) {}
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSView,
                      context: NSViewRepresentableContext<Self>) -> CGSize? {
        CGSize(width: proposal.width?.native ?? 60, height: 40)
    }
}
@main struct CheckEffects {
    static func main() {
        initializeApp()
        precondition(checkTransformTable())
        let moved = NSView(frame: CGRect())
        let transform = CGAffineTransform(a: 1, b: 0, c: 0, d: 1, tx: 11, ty: 7)
        let mapped = _TransformEffect(transform: transform).effectValue(size: CGSize())
        precondition(mapped.m31.native == 11 && mapped.m32.native == 7)
        let transformed = Region(source: moved).transformEffect(transform)
        let parent = NSHostingView(rootView: transformed)
        parent.frame = CGRect(origin: CGPoint(), size: CGSize(width: 140, height: 100))
        let panel = attachPanel(parent)
        defer { withExtendedLifetime(panel) {} }
        parent.layout()
        let coords = parent.convert(moved.bounds, from: moved)
        precondition(coords.origin.x == 11 && coords.origin.y == 37)
        precondition(coords.size.width == 140 && coords.size.height == 40)
        print("SwiftUI affine effect translated a mounted view without changing its layout size")
        let source = NSView(frame: CGRect())
        let region = Region(source: source).visualEffect { effect, proxy in
            effect.opacity(proxy.size.height / 80).opacity(proxy.size.width / 200)
        }
        let host = NSHostingView(rootView: region)
        host.frame = CGRect(origin: CGPoint(), size: CGSize(width: 100, height: 120))
        let window = attachPanel(host)
        defer { withExtendedLifetime(window) {} }
        for width in [100.0, 150.0, 80.0] {
            host.frame = CGRect(origin: CGPoint(), size: CGSize(width: width, height: 120))
            host.layout()
            precondition(source.frame.size.width == width && source.frame.size.height == 40)
            var current: NSView? = source
            var alpha = 1.0
            while let view = current {
                alpha *= view.alphaValue()
                current = view.superview()
            }
            precondition(abs(alpha - width / 400) < 0.00001)
        }
        print("SwiftUI visualEffect composed two opacities and followed three layout sizes in AppKit")
    }
}
