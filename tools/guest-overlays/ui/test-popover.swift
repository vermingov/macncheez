// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestPanels
import GuestPlaybackTest
import GuestMenuTest
import SwiftUI
import UIAdditions

private final class Record {
    weak var view: NSView?
    var dismiss: DismissAction?
}
private struct Marker: NSViewRepresentable {
    let record: Record
    func makeNSView(context: NSViewRepresentableContext<Self>) -> NSView { NSView(frame: CGRect()) }
    func updateNSView(_ view: NSView, context: NSViewRepresentableContext<Self>) {
        record.view = view
        record.dismiss = context.environment.dismiss
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSView,
                      context: NSViewRepresentableContext<Self>) -> CGSize? {
        CGSize(width: 120, height: 80)
    }
}
private func refresh() {
    refreshApplication()
    playFrames(0.1)
}

@main struct CheckPopover {
    static func main() {
        initializeApp()
        for attachment in [PopoverAttachmentAnchor.rect(.bounds), .point(.center)] {
            let record = Record()
            var shown = false
            var writes = 0
            let flag = Binding(get: { shown }, set: { shown = $0; writes += 1 })
            let root = Color.blue.popover(isPresented: flag, attachmentAnchor: attachment, arrowEdge: .leading) {
                Marker(record: record)
            }
            let host = NSHostingView(rootView: root)
            host.frame = CGRect(origin: CGPoint(), size: CGSize(width: 180, height: 90))
            let parent = attachPanel(host)
            defer { withExtendedLifetime(parent) {} }
            host.layout()
            refresh()
            precondition(record.view == nil)
            shown = true
            refresh()
            let panel = record.view!.window()!
            precondition(panel !== parent && panel.isVisible() != 0 && parent.attachedSheet() == nil)
            let offset = panel.frame().origin.x - parent.frame().origin.x
            switch attachment {
            case .rect: precondition(offset == 180)
            case .point: precondition(abs(offset - 90) <= 1)
            }
            precondition(panel.frame().origin.y - parent.frame().origin.y == 5)
            precondition(record.view!.frame.size.width == 120 && record.view!.frame.size.height == 80)
            let previous = record.dismiss!
            previous()
            refresh()
            precondition(!shown && writes == 1 && panel.isVisible() == 0)
            shown = true
            refresh()
            let replacement = record.view!.window()!
            previous()
            refresh()
            precondition(shown && replacement.isVisible() != 0 && writes == 1)
            shown = false
            refresh()
            precondition(writes == 1 && replacement.isVisible() == 0)
        }
        print("SwiftUI rectangular and point popovers opened, dismissed, reopened and rejected stale actions")
    }
}
