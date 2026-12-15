// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestPanels
import GuestMenuTest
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
        checkReader()
        checkAnchors()
    }
    static func checkAnchors() {
        Line.alternate = false
        let content = ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: CGFloat(2)) {
                ForEach(0..<100) { index in Line(index: index) }
            }
        }.defaultScrollAnchor(.bottom, for: .initialOffset)
            .defaultScrollAnchor(.center, for: .sizeChanges)
        let host = NSHostingView(rootView: content)
        host.frame = CGRect(origin: CGPoint(), size: CGSize(width: 240, height: 130))
        let window = attachPanel(host)
        defer { withExtendedLifetime(window) {} }
        host.layout()
        let scroll = findChild(host, DarlingScroll.self) as! DarlingScroll
        let clip = scroll.contentView()
        precondition(clip.bounds.origin.y == 2598 - clip.bounds.size.height)
        clip.scroll(to: CGPoint(x: 0, y: 1200))
        scroll.reflectScrolledClipView(clip)
        scroll.resizeDocument()
        precondition(clip.bounds.origin.y == 1200)
        host.frame = CGRect(origin: CGPoint(), size: CGSize(width: 240, height: 170))
        host.layout()
        let newScroll = findChild(host, DarlingScroll.self) as! DarlingScroll
        precondition(newScroll === scroll && clip.bounds.size.height == 170)
        precondition(clip.bounds.origin.y == 1180)
        host.frame = CGRect(origin: CGPoint(), size: CGSize(width: 240, height: 130))
        host.layout()
        precondition(clip.bounds.origin.y == 1200)
        print("SwiftUI initial bottom anchor and independent center anchor preserved user scrolling on resize")
    }
    static func checkReader() {
        Line.alternate = false
        Line.seen.removeAll()
        var proxy: ScrollViewProxy?
        var target = ScrollPosition(idType: Int.self)
        let binding = Binding(get: { target }, set: { target = $0 })
        let reader = ScrollViewReader { handle in
            proxy = handle
            return ScrollView(.vertical, showsIndicators: true) {
                LazyVStack(alignment: .leading, spacing: CGFloat(2)) {
                    ForEach(10..<110, id: \.self) { index in Line(index: index) }
                }
            }.scrollIndicators(.visible, axes: .vertical)
                .scrollIndicators(.never, axes: .vertical)
                .scrollPosition(binding, anchor: .center)
        }
        let host = NSHostingView(rootView: reader)
        host.frame = CGRect(origin: CGPoint(), size: CGSize(width: 240, height: 130))
        let window = attachPanel(host)
        defer { withExtendedLifetime(window) {} }
        host.layout()
        let scroll = findChild(host, DarlingScroll.self) as! DarlingScroll
        let clip = scroll.contentView()
        precondition(scroll.hasVerticalScroller() == 0)
        proxy!.scrollTo(60, anchor: .topLeading)
        precondition(clip.bounds.origin.y == 1300 && Line.seen.contains(60))
        proxy!.scrollTo(61)
        precondition(clip.bounds.origin.y == 1300)
        proxy!.scrollTo(85, anchor: .center)
        precondition(clip.bounds.origin.y == 1897)
        proxy!.scrollTo(1001)
        precondition(clip.bounds.origin.y == 1897 && Line.seen.count < 25)
        target.scrollTo(id: 30)
        refreshApplication()
        precondition(clip.bounds.origin.y == 467 && target.viewID(type: Int.self) == 30)
        target.scrollTo(id: 40, anchor: .topLeading)
        refreshApplication()
        precondition(clip.bounds.origin.y == 780 && target.viewID(type: String.self) == nil)
        print("ScrollViewReader reached off-screen IDs and preserved offsets for visible and absent IDs")
    }
    static func check(alternate: Bool) {
        Line.seen.removeAll()
        Line.alternate = alternate
        var offsets: [(Double, Double)] = []
        var phases: [ScrollPhase] = []
        var position: Double?
        var target = ScrollPosition(idType: Int.self)
        var writes = 0
        let binding = Binding(get: { target }, set: { target = $0; writes += 1 })
        let content = ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: CGFloat(2)) {
                ForEach(0..<100) { index in Line(index: index) }
            }
        }
        .scrollPosition(binding)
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
        target.scrollTo(edge: .bottom)
        refreshApplication()
        let bottom = 2598 - clip.bounds.size.height
        precondition(clip.bounds.origin.y == bottom)
        target.scrollTo(edge: .top)
        refreshApplication()
        precondition(clip.bounds.origin.y == 0)
        target.scrollTo(y: CGFloat(1300))
        refreshApplication()
        precondition(clip.bounds.origin.y == 1300 && childCount(rows) == count)
        target.scrollTo(y: CGFloat(10000))
        refreshApplication()
        precondition(clip.bounds.origin.y == bottom)
        target.scrollTo(y: CGFloat(-100))
        refreshApplication()
        precondition(clip.bounds.origin.y == 0 && !target.isPositionedByUser && writes == 0)
        testGesture(scroll)
        refreshApplication()
        precondition(target.isPositionedByUser && writes == 1)
        precondition(phases == [.tracking, .interacting, .decelerating, .idle])
        precondition(clip.bounds.origin.y > 0 && position == clip.bounds.origin.y)
        precondition(offsets.last?.1 == position)
        target.scrollTo(edge: .top)
        refreshApplication()
        precondition(clip.bounds.origin.y == 0 && !target.isPositionedByUser)
        print("SwiftUI scroll binding followed points, clamped offsets, edges and native user takeover")
        print("SwiftUI observed the native scroll geometry and all four gesture phases")
    }
}
