// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestPanels
import GuestPlaybackTest
import GuestMenuTest
import SwiftUI
import UIAdditions

private struct Item: Identifiable {
    let id: Int
}
private struct Marker: NSViewRepresentable {
    let id: Int
    static var actions = [Int: DismissAction]()
    func makeNSView(context: NSViewRepresentableContext<Self>) -> NSView { NSView(frame: CGRect()) }
    func updateNSView(_ view: NSView, context: NSViewRepresentableContext<Self>) {
        Self.actions[id] = context.environment.dismiss
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSView,
                      context: NSViewRepresentableContext<Self>) -> CGSize? {
        CGSize(width: 120, height: 80)
    }
}
private func mount<V: View>(_ root: V) -> NSWindow {
    let host = NSHostingView(rootView: root)
    host.frame = CGRect(origin: CGPoint(), size: CGSize(width: 360, height: 300))
    let window = attachPanel(host)
    host.layout()
    playFrames(0.1)
    return window
}
private func refresh() {
    refreshApplication()
    playFrames(0.1)
}
@main struct CheckPresentation {
    static func main() {
        initializeApp()
        var shown = false
        var writes = 0
        var ended = 0
        let flag = Binding(get: { shown }, set: { shown = $0; writes += 1 })
        let window = mount(Color.red.sheet(isPresented: flag, onDismiss: { ended += 1 }) { Marker(id: 1) })
        precondition(window.attachedSheet() == nil && Marker.actions.isEmpty)
        shown = true
        refresh()
        guard window.attachedSheet() != nil, let first = Marker.actions[1] else {
            preconditionFailure("missing sheet or environment")
        }
        EnvironmentValues().dismiss()
        precondition(shown && ended == 0)
        first()
        precondition(window.attachedSheet() == nil && !shown && ended == 1 && writes == 1)
        shown = true
        refresh()
        first()
        precondition(window.attachedSheet() != nil && shown && ended == 1)
        shown = false
        refresh()
        precondition(window.attachedSheet() == nil && ended == 2 && writes == 1)
        print("Boolean sheet, environment dismiss, stale action and binding reset passed")
        var item: Item? = Item(id: 2)
        let data = Binding(get: { item }, set: { item = $0; writes += 1 })
        let parent = mount(Color.blue.sheet(item: data, onDismiss: { ended += 1 }) { Marker(id: $0.id) })
        guard let old = parent.attachedSheet(), let action = Marker.actions[2] else {
            preconditionFailure("missing item sheet")
        }
        item = Item(id: 3)
        refresh()
        guard let next = parent.attachedSheet(), old !== next, Marker.actions[3] != nil else {
            preconditionFailure("item replacement failed")
        }
        action()
        precondition(ended == 3 && item?.id == 3 && writes == 1)
        parent.endSheet(next)
        precondition(parent.attachedSheet() == nil && item == nil && ended == 4 && writes == 2)
        print("SwiftUI item sheet replacement and AppKit dismissal passed")
    }
}
