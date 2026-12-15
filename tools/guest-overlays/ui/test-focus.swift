// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestAccessibility
import GuestPanels
import GuestPlaybackTest
import SwiftUI
import UIAdditions

private final class FocusProbe {
    var active = false
    var request: ((Bool) -> Void)?
}
private struct Plain: View {
    let probe: FocusProbe
    @AccessibilityFocusState private var active: Bool
    var body: some View {
        probe.active = active
        probe.request = { active = $0 }
        return Color.red.accessibilityFocused($active)
    }
}
private struct Target: View {
    let probe: FocusProbe
    @AccessibilityFocusState private var active: Bool
    var body: some View {
        probe.active = active
        probe.request = { active = $0 }
        return Color.blue.accessibilityLabel("Target").accessibilityFocused($active)
    }
}
@main struct CheckFocus {
    static func main() {
        initializeApp()
        let first = FocusProbe()
        let second = FocusProbe()
        let a = NSHostingView(rootView: Target(probe: first))
        let b = NSHostingView(rootView: Plain(probe: second))
        a.frame = CGRect(origin: CGPoint(), size: CGSize(width: 120, height: 70))
        b.frame = a.frame
        let one = attachPanel(a)
        let two = attachPanel(b)
        defer {
            first.request = nil
            second.request = nil
            withExtendedLifetime((one, two)) {}
        }
        func settle() {
            playFrames(0.06)
            a.layout()
            b.layout()
        }
        settle()
        let left = findChild(a, DarlingAccessibilitySurface.self) as! DarlingAccessibilitySurface
        let right = findChild(b, DarlingAccessibilitySurface.self) as! DarlingAccessibilitySurface
        precondition(left.accessibilityLabel != nil && left.accessibilityFocused == 0)
        first.request!(true)
        settle()
        precondition(first.active && left.accessibilityFocused == 1)
        right.accessibilityFocused = 1
        settle()
        precondition(!first.active && left.accessibilityFocused == 0)
        precondition(second.active && right.accessibilityFocused == 1)
        second.request!(false)
        settle()
        precondition(!second.active && right.accessibilityFocused == 0)
        left.accessibilityFocused = 1
        settle()
        precondition(first.active)
        a.removeFromSuperview()
        settle()
        precondition(left.accessibilityFocused == 0)
        left.accessibilityFocused = 1
        precondition(left.accessibilityFocused == 0)
        print("SwiftUI accessibility focus followed state, native transfer, dismissal and detachment")
    }
}
