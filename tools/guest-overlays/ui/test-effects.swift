// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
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
