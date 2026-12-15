// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestPanels
import SwiftUI
import UIAdditions

@_silgen_name("testGesture")
private func testGesture(_ view: DarlingScroll)

private struct Line: NSViewRepresentable {
    let index: Int
    static var alternate = false
    static var seen = Set<Int>()
    func makeNSView(context: NSViewRepresentableContext<Self>) -> NSView {
        Self.seen.insert(index)
        return NSView(frame: CGRect())
    }
    func updateNSView(_ view: NSView, context: NSViewRepresentableContext<Self>) {}
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSView,
                      context: NSViewRepresentableContext<Self>) -> CGSize? {
        CGSize(width: 80, height: Self.alternate ? (index % 2 == 0 ? 18 : 30) : 24)
    }
}
@main struct CheckScroll {
    static func main() {
        initializeApp()
        check(alternate: false)
        check(alternate: true)
    }
    static func check(alternate: Bool) {
        Line.seen.removeAll()
        Line.alternate = alternate
        var offsets: [(Double, Double)] = []
        var phases: [ScrollPhase] = []
        var position: Double?
        let content = ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: CGFloat(2)) {
                ForEach(0..<100) { index in Line(index: index) }
            }
        }
        .onScrollGeometryChange(for: Double.self, of: { $0.contentOffset.y }) {
            offsets.append(($0, $1))
        }
        .onScrollPhaseChange { old, new, context in
            precondition(old == (phases.last ?? .idle))
            precondition(new.isScrolling == (new != .idle))
            phases.append(new)
            let geometry = context.geometry
            precondition(geometry.contentSize.height == 2598 && geometry.containerSize.width == 240)
            position = geometry.contentOffset.y
        }
        let host = NSHostingView(rootView: content)
        host.frame = CGRect(origin: CGPoint(), size: CGSize(width: 240, height: alternate ? 104 : 130))
        let window = attachPanel(host)
        defer { withExtendedLifetime(window) {} }
        host.layout()
        guard let scroll = findChild(host, DarlingScroll.self) as? DarlingScroll else {
            preconditionFailure("missing scroll view")
        }
        guard let rows = findChild(scroll, DarlingRows.self) as? DarlingRows else {
            preconditionFailure("missing lazy rows")
        }
        precondition(rows.frame.size.height == 2598)
        let count = alternate ? 4 : 5
        precondition(childCount(rows) == count && Line.seen == Set(0..<count))
        let clip = scroll.contentView()
        clip.scroll(to: CGPoint(x: 0, y: 1300))
        scroll.reflectScrolledClipView(clip)
        precondition(clip.bounds.origin.y == 1300 && childCount(rows) == count)
        precondition(Line.seen == Set(0..<count).union(50..<(50+count)))
        clip.scroll(to: CGPoint(x: 0, y: 0))
        scroll.reflectScrolledClipView(clip)
        precondition(childCount(rows) == count && Line.seen.count == 2 * count)
        precondition(offsets.count == 2 && offsets[0] == (0, 1300) && offsets[1] == (1300, 0))
        precondition(phases.isEmpty)
        print("Lazy SwiftUI stack mounted \(count) of 100 rows, scrolled to row 50 and returned")
        testGesture(scroll)
        precondition(phases == [.tracking, .interacting, .decelerating, .idle])
        precondition(clip.bounds.origin.y > 0 && position == clip.bounds.origin.y)
        precondition(offsets.last?.1 == position)
        print("SwiftUI observed the native scroll geometry and all four gesture phases")
    }
}
