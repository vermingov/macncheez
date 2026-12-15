// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import Foundation
import GuestPanels
import GuestRendererTest
import GuestShaders
import SwiftUI
import UIAdditions

private func raster<V: View>(_ view: V) -> [UInt32] {
    let renderer = ImageRenderer(content: view)
    renderer.proposedSize = ProposedViewSize(width: CGFloat(32), height: CGFloat(32))
    renderer.scale = CGFloat(2)
    var pixels = [UInt32](repeating: 0, count: 4096)
    precondition(renderPixels(nil, renderer.cgImage!, &pixels))
    return pixels
}

@main struct CheckLayer {
    static func main() throws {
        initializeApp()
        let library = ShaderLibrary(url: URL(fileURLWithPath: CommandLine.arguments[1]))
        let shader = library.tint(._float(2), ._float3(0.5, 0, 1))
        let kernel = try shader.layerKernel()
        let again = try shader.layerKernel()
        precondition(kernel === again)
        do {
            _ = try library.tint(._float3(0, 1, 0), ._float(1)).layerKernel()
            preconditionFailure("Reordered arguments accepted")
        } catch ShaderError.incompatibleStage {}
        var row: [UInt8] = [100, 8, 24, 255, 200, 21, 60, 255, 7, 42, 9, 3]
        precondition(applyLayer(kernel, [0.5, 0.5, 0, 1], 4, &row, 2, 1, 12, 1))
        precondition(row == [75, 0, 42, 255, 100, 0, 60, 255, 7, 42, 9, 3])
        let source = Canvas { context, size in
            context.fill(Path(CGRect(origin: CGPoint(), size: size)), with: .color(.red))
            context.fill(Path(CGRect(origin: CGPoint(x: 16, y: 0), size: CGSize(width: 16, height: 32))),
                         with: .color(.blue))
        }
        let offset = CGSize(width: 2, height: 0)
        let base = raster(source)
        let disabled = raster(source.layerEffect(shader, maxSampleOffset: offset, isEnabled: false))
        precondition(base == disabled)
        let active = raster(source.layerEffect(shader, maxSampleOffset: offset))
        precondition(active[7] >> 24 > 95 && active[7] >> 24 <= 128 && active[7] & 255 == 255)
        precondition(active[27] >> 24 > 95 && (active[28] >> 8) & 255 > 200)
        precondition((active[63] >> 8) & 255 > 200)
        print("Metal layer effect verified linear sampling, RGBA stride, uniforms, scaled shift and disable")
    }
}
