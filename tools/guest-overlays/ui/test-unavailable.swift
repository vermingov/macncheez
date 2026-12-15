// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestPanels
import GuestPointerTest
import GuestDrawing
import GuestRendererTest
import SwiftUI
import UIAdditions

private struct Probe: NSViewRepresentable {
    let view: NSView
    func makeNSView(context: NSViewRepresentableContext<Self>) -> NSView { view }
    func updateNSView(_ view: NSView, context: NSViewRepresentableContext<Self>) {}
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSView, context: NSViewRepresentableContext<Self>) -> CGSize? {
        CGSize(width: 40, height: 18)
    }
}
private func mount<V: View>(_ root: V, check: (NSView) -> Void) {
    let host = NSHostingView(rootView: root)
    host.frame = CGRect(origin: CGPoint(), size: CGSize(width: 240, height: 160))
    let window = attachPanel(host)
    defer { withExtendedLifetime(window) {} }
    host.layout()
    check(host)
}
@main struct CheckUnavailable {
    static func main() {
        initializeApp()
        let views = (0..<4).map { _ in NSView(frame: CGRect()) }
        let label = Label(title: { Probe(view: views[1]) }, icon: { Probe(view: views[0]) })
        mount(label) { host in
            let frames = views.prefix(2).map { host.convert($0.bounds, from: $0) }
            precondition(frames[0].origin.x + 40 < frames[1].origin.x)
        }
        mount(label.labelStyle(.iconOnly)) { host in
            precondition(views[0].window() === host.window() && views[1].window() !== host.window())
        }
        var clicks = 0
        let unavailable = ContentUnavailableView(label: { label }, description: { Probe(view: views[2]) }) {
            Button(action: { clicks += 1 }) {
                Probe(view: views[3]).background(Color.blue, alignment: .center)
            }
        }
        mount(unavailable) { host in
            let frames = views.map { host.convert($0.bounds, from: $0) }
            for index in 1..<4 {
                precondition(frames[index].origin.y >= frames[index-1].origin.y + 18)
                precondition(abs(frames[index].origin.x - 100) < 1)
            }
            let point = CGPoint(x: 120, y: frames[3].origin.y + 9)
            precondition(tapHostedView(host, point) > 0 && clicks == 1)
        }
        func pixels(_ name: String) -> [UInt32] {
            let renderer = ImageRenderer(content: Image(systemName: name))
            let output = renderer.cgImage!
            precondition(CGImageGetWidth(output) == 16 && CGImageGetHeight(output) == 16)
            var values = [UInt32](repeating: 0, count: 4096)
            precondition(renderPixels(nil, output, &values))
            let covered = values.filter { $0 & 255 > 128 }.count
            precondition(covered > 64 && covered < 3900)
            return values
        }
        precondition(pixels("wifi.slash") != pixels("checkmark"))
        precondition(copyDesktopSymbol("nonexistent") == nil)
        var heights: [Double] = []
        for detail in [nil, Text(verbatim: "Try again")] {
            let view = ContentUnavailableView(LocalizedStringKey(stringLiteral: "Offline"),
                                              systemImage: "wifi.slash", description: detail)
            mount(view) { host in
                heights.append(host.intrinsicContentSize().height)
            }
        }
        precondition(heights[0] > 30 && heights[1] > heights[0])
        print("SwiftUI labels, unavailable view layout, optional detail and actionable button passed")
    }
}
