// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestPanels
import GuestPointerTest
import GuestPlaybackTest
import GuestToolbar
import SwiftUI
import UIAdditions

@main struct CheckToolbar {
    static func main() {
        initializeApp()
        var hits = 0
        let view = Color.white.toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button("New") { hits += 1 }.buttonStyle(LinkButtonStyle())
            }
        }
        let host = NSHostingView(rootView: AnyView(view))
        let window = createSceneWindow(host, CGSize(width: 340, height: 240))
        showSceneWindow(window) {}
        defer { window.close() }
        host.layout()
        playFrames(0.15)
        guard let child = primaryToolbarView(window) else { preconditionFailure("missing toolbar item") }
        let size = child.frame.size
        let taps = tapHostedView(child, CGPoint(x: size.width / 2, y: size.height / 2))
        precondition(size.width > 0 && size.height > 0 && child.window() === window)
        precondition(taps > 0 && hits == 1)
        host.rootView = AnyView(Color.blue)
        host.layout()
        playFrames(0.15)
        precondition(primaryToolbarView(window) == nil)
        print("SwiftUI primary toolbar action mounted in AppKit, handled a tap and detached")
    }
}
