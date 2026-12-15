// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestPanels
import GuestPointerTest
import GuestMenuTest
import GuestRendererTest
import SwiftUI
import UIAdditions

@main struct CheckList {
    static func main() {
        initializeApp()
        var selected: Int? = 27
        var writes = 0
        let selection = Binding(get: { selected }, set: { selected = $0; writes += 1 })
        let list = List(selection: selection) {
            ForEach(20..<60, id: \.self) { i in Text(verbatim: String(i)).tag(i + 7) }
        }.listStyle(SidebarListStyle())
        let host = NSHostingView(rootView: list)
        host.frame = CGRect(origin: CGPoint(), size: CGSize(width: 210, height: 145))
        let window = attachPanel(host)
        defer { withExtendedLifetime(window) {} }
        host.layout()
        let rows = findChild(host, DarlingRows.self) as! DarlingRows
        let first = childAt(rows, 0)
        let second = childAt(rows, 1)
        let initial = findChild(first, DarlingSelection.self) as! DarlingSelection
        let next = findChild(second, DarlingSelection.self) as! DarlingSelection
        precondition(childCount(rows) >= 2 && childCount(rows) < 40)
        precondition(first.frame.size.width == rows.frame.size.width && first.frame.size.width > 170)
        precondition(initial.isAccessibilitySelected() == 1 && next.isAccessibilitySelected() == 0)
        precondition(drawPixels(initial) > 0 && drawPixels(next) == 0)
        precondition(tapHostedView(second, CGPoint(x: 170, y: 10)) > 0)
        refreshApplication()
        precondition(selected == 28 && writes == 1)
        precondition(initial.isAccessibilitySelected() == 0 && next.isAccessibilitySelected() == 1)
        precondition(drawPixels(initial) == 0 && drawPixels(next) > 0)
        selected = nil
        refreshApplication()
        precondition(next.isAccessibilitySelected() == 0)
        let untagged = List(selection: selection) {
            ForEach(30..<50, id: \.self) { i in Text(verbatim: String(i)) }
        }
        let plain = NSHostingView(rootView: untagged)
        plain.frame = host.frame
        let otherWindow = attachPanel(plain)
        defer { withExtendedLifetime(otherWindow) {} }
        plain.layout()
        let otherRows = findChild(plain, DarlingRows.self) as! DarlingRows
        precondition(tapHostedView(childAt(otherRows, 1), CGPoint(x: 10, y: 10)) > 0)
        precondition(selected == 31 && writes == 2)
        print("SwiftUI sidebar selection, row-wide taps, highlights, explicit tags and ForEach IDs passed")
    }
}
