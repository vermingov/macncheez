// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestPanels
import GuestDrawing
import GuestRendererTest
import SwiftUI
import UIAdditions

private func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> CGRect {
    CGRect(origin: CGPoint(x: x, y: y), size: CGSize(width: w, height: h))
}

@main struct CheckCanvas {
    static func main() {
        initializeApp()
        let renderer = ImageRenderer(content: Color.blue)
        renderer.proposedSize = ProposedViewSize(width: CGFloat(8), height: CGFloat(8))
        let bitmap = renderer.cgImage!
        let image = Image(decorative: bitmap, scale: CGFloat(1), orientation: .up)
        let canvas = Canvas { context, size in
            var subset = context
            subset.clip(to: Path(rect(0, 0, 8, 16)))
            subset.scaleBy(x: CGFloat(2), y: CGFloat(1))
            subset.fill(Path(rect(0, 0, 16, 16)), with: .color(.red))
            context.fill(Path(rect(16, 0, 16, 16)), with: .color(.white))
            let resolved = context.resolve(image)
            precondition(resolved.size.width == 8 && resolved.size.height == 8)
            context.draw(resolved, in: rect(32, 0, 16, 16))
            var filtered = context
            var matrix = ColorMatrix()
            matrix.r1 = 0
            matrix.r3 = 1
            matrix.b3 = 0
            filtered.addFilter(.colorMatrix(matrix))
            filtered.opacity = 0.5
            filtered.draw(resolved, in: rect(48, 0, 16, 16))
            var inverse = context
            inverse.clip(to: Path(rect(44, 32, 8, 32)), options: .inverse)
            inverse.fill(Path(rect(32, 32, 32, 32)), with: .color(.white))
            let ramp = Gradient(colors: [.white, .black])
            context.fill(Path(rect(0, 16, 64, 16)), with: .linearGradient(ramp,
                         startPoint: CGPoint(x: 0, y: 16), endPoint: CGPoint(x: 64, y: 16)))
            context.fill(Path(ellipseIn: rect(0, 32, 32, 32)), with: .radialGradient(ramp,
                         center: CGPoint(x: 16, y: 48), startRadius: CGFloat(0), endRadius: CGFloat(16)))
        }
        let host = NSHostingView(rootView: canvas)
        host.frame = rect(0, 0, 64, 64)
        let window = attachPanel(host)
        defer { withExtendedLifetime(window) {} }
        host.layout()
        let surface = findChild(host, DarlingDrawingSurface.self) as! DarlingDrawingSurface
        var pixels = [UInt32](repeating: 0, count: 4096)
        precondition(renderPixels(surface, nil, &pixels))
        precondition(surface.frame.size.width == 64 && surface.frame.size.height == 64)
        func pixel(_ x: Int, _ y: Int) -> UInt32 { pixels[64*y+x] }
        precondition(pixel(4,8) >> 24 > 200 && pixel(12,8) == 0)
        precondition(pixel(24,8) == 0xffffffff && pixel(40,8) == sampleImage(bitmap))
        let filtered = pixel(56,8)
        precondition((127...128).contains(filtered >> 24) && (filtered >> 8) & 255 == 0)
        precondition((127...128).contains(filtered & 255))
        precondition(pixel(4,24) >> 24 > 215 && pixel(60,24) >> 24 < 40)
        precondition(pixel(16,48) >> 24 > 215 && pixel(30,48) >> 24 < 50)
        precondition(pixel(2,34) == 0 && pixel(40,48) == 0xffffffff && pixel(48,48) == 0)
        let snapshot = ImageRenderer(content: canvas)
        snapshot.proposedSize = ProposedViewSize(width: CGFloat(64), height: CGFloat(64))
        let output = snapshot.cgImage!
        var snapshotPixels = [UInt32](repeating: 0, count: 4096)
        precondition(renderPixels(nil, output, &snapshotPixels))
        precondition(CGImageGetWidth(output) == 64 && CGImageGetHeight(output) == 64)
        precondition(snapshotPixels == pixels)
        print("Mounted SwiftUI canvas resolved an image, isolated clips, drew gradients and filtered RGBA")
    }
}
