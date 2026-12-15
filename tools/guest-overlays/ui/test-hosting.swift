// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestPanels
import GuestHosting
import GuestHostingTest
import SwiftUI

private final class Fixture: NSHostingView<Color> {
    required init?(coder: NSCoder, rootView: Color) {
        super.init(coder: coder, rootView: rootView)
    }
    required init(rootView: Color) { super.init(rootView: rootView) }
}
@main struct CheckHosting {
    static func main() {
        initializeApp()
        let direct = hostingArchive(true)
        let generic = NSHostingView(coder: direct, rootView: Color.red)
        direct.finishDecoding()
        precondition(generic?.frame.size.width == 180 && generic?.rootView == .red)
        let ordinary = NSHostingView(rootView: Color.blue)
        precondition(ordinary.rootView == .blue)
        let decoder = hostingArchive(true)
        guard let host = Fixture(coder: decoder, rootView: .blue) else {
            preconditionFailure("Could not load a keyed archive")
        }
        decoder.finishDecoding()
        precondition(host.frame.origin.x == 7 && host.frame.origin.y == 9)
        precondition(host.frame.size.width == 180 && host.frame.size.height == 120)
        precondition(host.autoresizingMask() == 0x12 && host.rootView == .blue)
        let window = attachPanel(host)
        defer { withExtendedLifetime(window) {} }
        host.layout()
        host.rootView = .red
        host.layout()
        precondition(host.rootView == .red)
        let empty = hostingArchive(false)
        precondition(Fixture(coder: empty, rootView: .blue) == nil)
        empty.finishDecoding()
        let plain = Fixture(rootView: .red)
        precondition(plain.rootView == .red)
        print("NSHostingView subclass restored keyed geometry and retained the supplied SwiftUI root")
    }
}
