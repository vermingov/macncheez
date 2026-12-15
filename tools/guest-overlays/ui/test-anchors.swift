// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestPanels
import SwiftUI
import UIAdditions

private enum Frames: PreferenceKey {
    static var defaultValue: [Anchor<CGRect>] { [] }
    static func reduce(value: inout [Anchor<CGRect>], nextValue: () -> [Anchor<CGRect>]) {
        value += nextValue()
    }
}
@main struct CheckAnchors {
    static func main() {
        initializeApp()
        var frames: [CGRect] = []
        var behind = -1
        var missing = -1
        let box = Color.blue.anchorPreference(key: Frames.self, value: .bounds) { [$0] }
        let root = box.padding(CGFloat(8)).overlayPreferenceValue(Frames.self) { anchors in
            GeometryReader { proxy in
                frames = anchors.map { proxy[$0] }
                return Color.red
            }
        }.backgroundPreferenceValue(Frames.self) { anchors in
            behind = anchors.count
            return Color.blue
        }
        let host = NSHostingView(rootView: root.padding(CGFloat(3)))
        host.frame = CGRect(origin: CGPoint(), size: CGSize(width: 180, height: 100))
        let window = attachPanel(host)
        defer { withExtendedLifetime(window) {} }
        for width in [180.0, 240.0] {
            host.frame = CGRect(origin: CGPoint(), size: CGSize(width: width, height: 100))
            host.layout()
            precondition(frames.count == 1 && behind == 1)
            precondition(frames[0].origin.x == 8 && frames[0].origin.y == 8)
            precondition(frames[0].size.width == width - 22 && frames[0].size.height == 78)
        }
        var siblings: [CGRect] = []
        func fixed(_ width: Double) -> some View {
            box.frame(minWidth: CGFloat(width), idealWidth: nil, maxWidth: CGFloat(width),
                      minHeight: CGFloat(20), idealHeight: nil, maxHeight: CGFloat(20), alignment: .center)
        }
        let pair = Grid(horizontalSpacing: CGFloat(7)) {
            GridRow { TupleView((fixed(28), fixed(41))) }
        }.overlayPreferenceValue(Frames.self) { anchors in
            GeometryReader { proxy in
                siblings = anchors.map { proxy[$0] }
                return Color.red
            }
        }
        let two = NSHostingView(rootView: pair)
        two.frame = host.frame
        let pairWindow = attachPanel(two)
        defer { withExtendedLifetime(pairWindow) {} }
        two.layout()
        precondition(siblings.count == 2)
        precondition(siblings[0].size.width == 28 && siblings[1].size.width == 41)
        precondition(siblings[1].origin.x - siblings[0].origin.x == 35)
        let empty = Color.blue.overlayPreferenceValue(Frames.self) { anchors in
            missing = anchors.count
            return Color.red
        }
        let other = NSHostingView(rootView: empty)
        other.frame = host.frame
        let panel = attachPanel(other)
        defer { withExtendedLifetime(panel) {} }
        other.layout()
        precondition(missing == 0)
        print("SwiftUI bounds anchors, preference overlay, background, resizing and absent key passed")
    }
}
