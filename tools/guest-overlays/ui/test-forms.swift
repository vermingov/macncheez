// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import Observation
import GuestPanels
import SwiftUI
import UIAdditions

private final class Model: Observable { var value = "original" }

private struct Probe: NSViewRepresentable {
    let view: NSView
    let width: Double
    func makeNSView(context: NSViewRepresentableContext<Self>) -> NSView { view }
    func updateNSView(_ view: NSView, context: NSViewRepresentableContext<Self>) {}
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSView, context: NSViewRepresentableContext<Self>) -> CGSize? {
        CGSize(width: width, height: 18)
    }
}
private func mount<V: View>(_ root: V, check: (NSView) -> Void) {
    let host = NSHostingView(rootView: root)
    host.frame = CGRect(origin: CGPoint(), size: CGSize(width: 260, height: 150))
    let window = attachPanel(host)
    defer { withExtendedLifetime(window) {} }
    host.layout()
    check(host)
}
@main struct CheckForms {
    static func main() {
        initializeApp()
        let views = (0..<4).map { _ in NSView(frame: CGRect()) }
        let first = LabeledContent(content: { Probe(view: views[1], width: 38) },
                                   label: { Probe(view: views[0], width: 24) })
        let second = LabeledContent(content: { Probe(view: views[3], width: 42) },
                                    label: { Probe(view: views[2], width: 64) })
        mount(Form { TupleView((first, second)) }.formStyle(.columns)) { host in
            precondition(findChild(host, DarlingScroll.self) == nil)
            let frames = views.map { host.convert($0.bounds, from: $0) }
            let right = frames[0].origin.x + frames[0].size.width
            precondition(right == frames[2].origin.x + frames[2].size.width)
            precondition(frames[1].origin.x == frames[3].origin.x && frames[1].origin.x > right)
            precondition(frames[0].origin.y == frames[1].origin.y)
            precondition(frames[2].origin.y == frames[3].origin.y)
            precondition(frames[2].origin.y >= frames[0].origin.y + 18)
        }
        let extra = NSView(frame: CGRect())
        let section = Section(LocalizedStringKey(stringLiteral: "Options")) { Probe(view: extra, width: 48) }
        mount(Form { section }.formStyle(.grouped)) { host in
            precondition(findChild(host, DarlingScroll.self) != nil)
            precondition(extra.frame.size.width == 48)
        }
        let items = (0..<4).map { _ in NSView(frame: CGRect()) }
        let heading = Section(header: Probe(view: items[0], width: 42)) { Probe(view: items[1], width: 48) }
        let note = Section(footer: Probe(view: items[3], width: 46)) { Probe(view: items[2], width: 52) }
        mount(Form { TupleView((heading, note)) }) { host in
            let frames = items.map { host.convert($0.bounds, from: $0) }
            for index in 1..<4 {
                precondition(frames[index].origin.y >= frames[index-1].origin.y + 18)
            }
        }
        let model = Model()
        let box = Bindable(wrappedValue: model)
        precondition(box.wrappedValue === model)
        let binding = box.projectedValue.value
        binding.wrappedValue = "edited"
        precondition(model.value == "edited")
        model.value = "external"
        precondition(binding.wrappedValue == "external")
        let detail = NSView(frame: CGRect())
        let group = GroupBox(LocalizedStringKey(stringLiteral: "Account")) {
            Probe(view: detail, width: 68)
        }
        mount(group) { host in
            let frame = host.convert(detail.bounds, from: detail)
            precondition(frame.size.width == 68 && frame.origin.y > 10)
        }
        print("SwiftUI form columns aligned labels and values, grouped scrolling and section order passed")
    }
}
