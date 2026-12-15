// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestCommands
import GuestCommandTest
import GuestPanels
import GuestPlaybackTest
import SwiftUI
import UIAdditions

private final class Probe {
    var focus: Int?
    var request: ((Int?) -> Void)?
    var count = 0
}
private struct Target: View {
    let probe: Probe
    @FocusState private var key: Int?
    var body: some View {
        probe.focus = key
        probe.request = { key = $0 }
        return Color.blue.focusable().focused($key, equals: 1).onExitCommand { probe.count += 1 }
    }
}
@main struct CheckCommands {
    static func main() {
        initializeApp()
        let probe = Probe()
        let a = NSHostingView(rootView: Target(probe: probe))
        var other = 0
        let b = NSHostingView(rootView: Color.red.onExitCommand { other += 1 }.focusable())
        a.frame = CGRect(origin: CGPoint(), size: CGSize(width: 140, height: 50))
        b.frame = a.frame
        let window = attachPanel(a)
        defer { probe.request = nil; withExtendedLifetime(window) {} }
        window.contentView().addSubview(b)
        func settle() {
            playFrames(0.06)
            a.layout()
            b.layout()
        }
        settle()
        let first = findChild(a, DarlingCommandScope.self) as! DarlingCommandScope
        let second = findChild(b, DarlingCommandScope.self) as! DarlingCommandScope
        precondition(window.makeFirstResponder(first) != 0)
        settle()
        precondition(probe.focus == 1)
        precondition(!tryEscape(b, 0) && !tryEscape(a, 1 << 20))
        precondition(tryEscape(a, 0) && probe.count == 1)
        precondition(window.makeFirstResponder(second) != 0)
        settle()
        precondition(probe.focus == nil && !tryEscape(a, 0))
        precondition(tryEscape(b, 0) && other == 1)
        probe.request!(1)
        settle()
        precondition(window.firstResponder() as? DarlingCommandScope === first)
        first.cancelOperation(nil)
        precondition(probe.count == 2)
        probe.request!(nil)
        settle()
        precondition(window.firstResponder() as? DarlingCommandScope !== first && !tryEscape(a, 0))
        print("SwiftUI handled Escape only for keyboard focus and synchronized optional focus in both directions")
    }
}
