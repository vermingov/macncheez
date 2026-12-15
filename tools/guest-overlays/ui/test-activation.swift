// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestPanels
import GuestPointerTest
import SwiftUI
import UIAdditions

private func check<V: View>(_ view: V, allow: Bool, count: () -> Int) {
    let host = NSHostingView(rootView: view)
    host.frame = CGRect(origin: CGPoint(), size: CGSize(width: 128, height: 64))
    let window = attachPanel(host)
    defer { withExtendedLifetime(window) {} }
    host.layout()
    let center = CGPoint(x: 64, y: 32)
    let target = findChild(host, ActivationHost.self) as! ActivationHost
    target.layout()
    precondition((target.acceptsFirstMouse(nil) != 0) == allow)
    let hit = target.hitTest(center)!
    precondition((hit.acceptsFirstMouse(nil) != 0) == allow)
    let before = count()
    _ = tapHostedView(target, center)
    precondition(count() == before + 1)
}

@main struct CheckActivation {
    static func main() {
        initializeApp()
        var taps = 0
        let control = Color.blue.contentShape(Rectangle(), eoFill: false).onTapGesture(count: 1) { taps += 1 }
        check(control.allowsWindowActivationEvents(true), allow: true) { taps }
        check(control.allowsWindowActivationEvents(false), allow: false) { taps }
        check(control.staticAllowsWindowActivationEvents(), allow: true) { taps }
        print("Activation click policy reached the hit view and preserved subsequent tap gestures")
    }
}
