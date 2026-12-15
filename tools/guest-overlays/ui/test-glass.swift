// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestPanels
import GuestDrawing
import GuestRendererTest
import SwiftUI
import UIAdditions

private func raster<V: View>(_ view: V) -> [UInt32] {
    let renderer = ImageRenderer(content: view)
    renderer.proposedSize = ProposedViewSize(width: CGFloat(64), height: CGFloat(64))
    let image = renderer.cgImage!
    var pixels = [UInt32](repeating: 0, count: 4096)
    precondition(renderPixels(nil, image, &pixels))
    return pixels
}
@main struct CheckGlass {
    static func main() {
        initializeApp()
        let backdrop = Canvas { context, size in
            context.fill(Path(CGRect(origin: CGPoint(), size: size)), with: .color(.red))
            context.fill(Path(CGRect(origin: CGPoint(x: 32, y: 0), size: CGSize(width: 32, height: 64))),
                         with: .color(.blue))
        }
        let clear = Color.black.opacity(0)
        let glass = clear.glassEffect(.regular, in: Ellipse()).background(backdrop, alignment: .center)
            .environment(\.colorScheme, .light)
        let original = raster(backdrop)
        let pixels = raster(glass)
        let opaque = raster(glass.environment(\.accessibilityReduceTransparency, true))
        let middle = 32 * 64
        precondition(original[0] == pixels[0] && original[63] == pixels[63])
        precondition(pixels[middle+12] != original[middle+12])
        precondition(pixels[middle+30] >> 24 < pixels[middle+18] >> 24)
        precondition((pixels[middle+34] >> 8) & 255 < (pixels[middle+46] >> 8) & 255)
        precondition(opaque[middle+18] == opaque[middle+46] && opaque[0] == original[0])
        let host = NSHostingView(rootView: glass)
        host.frame = CGRect(origin: CGPoint(), size: CGSize(width: 64, height: 64))
        let panel = attachPanel(host)
        defer { withExtendedLifetime(panel) {} }
        host.layout()
        let surface = findChild(host, DarlingGlassSurface.self) as! DarlingGlassSurface
        precondition(surface.hitTest(CGPoint(x: 20, y: 20)) == nil && drawPixels(surface) > 40)
        print("SwiftUI glass sampled a split backdrop, clipped to an ellipse and honored reduced transparency")
    }
}
