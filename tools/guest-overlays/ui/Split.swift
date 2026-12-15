// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestPanels
import SwiftUI

public struct HSplitView<Content: View>: View {
    private let content: Content
    public init(content: () -> Content) { self.content = content() }
    public var body: some View { _VariadicView.Tree(SplitRoot()) { content } }
}

private struct SplitRoot: _VariadicView_UnaryViewRoot {
    func body(children: _VariadicView_Children) -> some View {
        let panes = (children.startIndex..<children.endIndex).map { children[$0] }
        return SplitPanes(children: panes)
    }
}

package struct SplitPanes<Child: View>: NSViewRepresentable {
    let children: [Child]
    package init(children: [Child]) { self.children = children }

    package func makeNSView(context: NSViewRepresentableContext<Self>) -> NSSplitView {
        let split = newHorizontalSplit()
        refresh(split)
        return split
    }

    package func updateNSView(_ split: NSSplitView, context: NSViewRepresentableContext<Self>) {
        refresh(split)
    }

    package func refresh(_ split: NSSplitView) {
        let oldCount = paneCount(split)
        while paneCount(split) > children.count {
            pane(split, paneCount(split)-1).removeFromSuperview()
        }
        for (index, child) in children.enumerated() {
            if index < oldCount {
                let host = pane(split, index) as! NSHostingView<Child>
                host.rootView = child
            } else {
                let host = NSHostingView(rootView: child)
                let size = split.bounds.size
                let gaps = Double(children.count - 1) * split.dividerThickness()
                let width = max(0, size.width - gaps) / Double(children.count)
                host.frame = CGRect(origin: CGPoint(), size: CGSize(width: width, height: size.height))
                split.addSubview(host)
            }
        }
        if oldCount != children.count { split.adjustSubviews() }
    }
}
