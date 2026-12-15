// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestPanels
import SwiftUI
import UIAdditions

private struct Cell: NSViewRepresentable {
    let view: NSView
    let size: CGSize
    init(_ width: Double, _ height: Double) {
        size = CGSize(width: width, height: height)
        view = NSView(frame: CGRect(origin: CGPoint(), size: size))
    }
    func makeNSView(context: NSViewRepresentableContext<Self>) -> NSView { view }
    func updateNSView(_ view: NSView, context: NSViewRepresentableContext<Self>) {
        precondition(view === self.view)
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSView,
                      context: NSViewRepresentableContext<Self>) -> CGSize? { size }
}

private func checkMountedGrid() {
    let a = Cell(40, 20), b = Cell(100, 30)
    let c = Cell(80, 40), d = Cell(50, 20)
    let grid = Grid(horizontalSpacing: CGFloat(10), verticalSpacing: CGFloat(4)) {
        TupleView((GridRow { TupleView((a, b)) }, GridRow { TupleView((c, d)) }))
    }
    let host = NSHostingView(rootView: grid)
    host.frame = CGRect(origin: CGPoint(), size: CGSize(width: 190, height: 74))
    let window = attachPanel(host)
    withExtendedLifetime(window) { host.layout() }
    let expected = [(20.0, 5.0), (90, 0), (0, 34), (115, 44)]
    for (cell, point) in zip([a, b, c, d], expected) {
        precondition(cell.view.superview() != nil)
        let frame = host.convert(cell.view.bounds, from: cell.view)
        precondition(frame.origin.x == point.0 && frame.origin.y == point.1)
        precondition(frame.size.width == cell.size.width && frame.size.height == cell.size.height)
    }
    print("Mounted SwiftUI grid placed four AppKit cells in two shared columns")
}

private func checkLabels() {
    let a = Cell(40, 20), b = Cell(50, 25)
    let localized = LabeledContent(LocalizedStringKey(stringLiteral: "Højde")) { a }
    let literal = LabeledContent("Bredde: 50".prefix(6)) { b }
    for (row, cell) in [(localized, a), (literal, b)] {
        let host = NSHostingView(rootView: row)
        host.frame = CGRect(origin: CGPoint(), size: CGSize(width: 240, height: 48))
        let window = attachPanel(host)
        defer { withExtendedLifetime(window) {} }
        host.layout()
        precondition(cell.view.superview() != nil)
        let frame = host.convert(cell.view.bounds, from: cell.view)
        precondition(frame.origin.x > 0 && frame.size.width == cell.size.width)
    }
    print("SwiftUI mounted labeled rows with localized and substring titles")
}

@main struct CheckSplit {
    static func main() {
        initializeApp()
        checkLabels()
        checkFlexibleCell()
        checkMountedGrid()
        let content = HSplitView { TupleView((Color.red, Color.blue)) }
        let host = NSHostingView(rootView: content)
        host.frame = CGRect(origin: CGPoint(), size: CGSize(width: 400, height: 140))
        let window = attachPanel(host)
        withExtendedLifetime(window) { host.layout() }
        guard let native = findChild(host, NSSplitView.self) as? NSSplitView else { preconditionFailure("missing AppKit split view") }
        precondition(paneCount(native) == 2 && native.frame.size.width == 400)
        let split = newHorizontalSplit()
        split.frame = CGRect(origin: CGPoint(), size: CGSize(width: 400, height: 140))
        let pair = SplitPanes(children: [Color.red, Color.blue])
        pair.refresh(split)
        precondition(paneCount(split) == 2)
        let first = pane(split, 0), second = pane(split, 1)
        precondition(first.frame.size.width > 0 && second.frame.size.width > 0)
        split.setPosition(120, ofDividerAt: 0)
        let divider = split.dividerThickness()
        precondition(first.frame.size.width == 120 && second.frame.origin.x == 120 + divider)
        pair.refresh(split)
        precondition(pane(split, 0) === first && pane(split, 1) === second)
        precondition(first.frame.size.width == 120)
        SplitPanes(children: [Color.blue]).refresh(split)
        precondition(paneCount(split) == 1 && first.frame.size.width == 400)
        print("SwiftUI split hosting, native divider resize, state retention and removal passed")
    }
}

private struct FlexibleCell: NSViewRepresentable {
    let source: NSView
    func makeNSView(context: NSViewRepresentableContext<Self>) -> NSView { source }
    func updateNSView(_ view: NSView, context: NSViewRepresentableContext<Self>) {}
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSView,
                      context: NSViewRepresentableContext<Self>) -> CGSize? {
        CGSize(width: proposal.width?.native ?? 500, height: 12)
    }
}
private func checkFlexibleCell() {
    let left = Cell(40, 20), right = Cell(50, 20)
    let narrow = Cell(10, 14), fill = NSView(frame: CGRect())
    let grid = Grid(horizontalSpacing: CGFloat(10), verticalSpacing: CGFloat(4)) {
        TupleView((GridRow { TupleView((left.gridColumnAlignment(.trailing), right)) },
                   GridRow { TupleView((narrow, Cell(35, 14))) },
                   GridRow { FlexibleCell(source: fill).gridCellColumns(2).gridCellUnsizedAxes(.horizontal) }))
    }
    let host = NSHostingView(rootView: grid)
    host.frame = CGRect(origin: CGPoint(), size: CGSize(width: 240, height: 90))
    let window = attachPanel(host)
    defer { withExtendedLifetime(window) {} }
    host.layout()
    let a = host.convert(left.view.bounds, from: left.view)
    let b = host.convert(narrow.view.bounds, from: narrow.view)
    precondition(a.origin.x + a.size.width == b.origin.x + b.size.width)
    precondition(fill.frame.size.width == 100)
    print("Grid alignment, two-column span and unsized flexible cell passed")
}
