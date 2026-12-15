// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestPanels
import GuestDrawing
import GuestRendererTest
import GuestPlaybackTest
import SwiftUI
import UIAdditions

private func show(_ appearance: MaterialActiveAppearance, active: Bool, dark: Bool) -> UInt32 {
    let visible = Binding(get: { true }, set: { _ in })
    let view = Color.blue.sheet(isPresented: visible) {
        Text(verbatim: "Surface").presentationBackground(Material.bar).padding(CGFloat(20))
            .materialActiveAppearance(appearance)
            .environment(\.windowAppearsActive, active)
            .environment(\.colorScheme, dark ? .dark : .light)
    }
    let host = NSHostingView(rootView: view)
    host.frame = CGRect(origin: CGPoint(), size: CGSize(width: 350, height: 190))
    let parent = attachPanel(host)
    host.layout()
    playFrames(0.1)
    let sheet = parent.attachedSheet()!
    let content = sheet.contentView()!
    let surface = findChild(content, DarlingMaterialView.self) as! DarlingMaterialView
    precondition(surface.material == 10 && surface.blendingMode == 1)
    precondition(surface.state == (appearance == .active || (active && appearance == .automatic) ? 1 : 2))
    precondition(surface.frame.size.width == content.bounds.size.width && surface.frame.size.height == content.bounds.size.height)
    var pixels = [UInt32](repeating: 0, count: 4096)
    precondition(renderPixels(surface, nil, &pixels))
    let color = pixels[32*64+32]
    precondition(color & 255 == 255)
    parent.endSheet(sheet)
    return color
}
@main struct CheckMaterial {
    static func main() {
        initializeApp()
        let normal = show(.automatic, active: false, dark: false)
        let active = show(.active, active: false, dark: false)
        precondition(active != normal)
        precondition(show(.automatic, active: true, dark: false) == active)
        precondition(show(.inactive, active: true, dark: false) == normal)
        precondition(show(.active, active: true, dark: true) >> 24 < 128)
        print("SwiftUI sheets applied nested bar materials, explicit and automatic activity, and color scheme")
    }
}
