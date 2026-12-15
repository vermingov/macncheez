// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestPanels
import GuestDrawing
import GuestRendererTest
import SwiftUI
import UIAdditions

@main struct CheckImage {
    static func main() {
        initializeApp()
        let renderer = ImageRenderer(content: Color.red)
        renderer.proposedSize = ProposedViewSize(width: CGFloat(72), height: CGFloat(32))
        renderer.scale = CGFloat(2)
        let red = renderer.cgImage!
        precondition(CGImageGetWidth(red) == 144 && CGImageGetHeight(red) == 64)
        let first = sampleImage(red)
        precondition(first >> 24 > 200 && (first >> 8) & 255 < 100 && first & 255 == 255)
        renderer.content = .blue
        renderer.scale = CGFloat(0.5)
        let blue = renderer.cgImage!
        precondition(CGImageGetWidth(blue) == 36 && CGImageGetHeight(blue) == 16)
        let second = sampleImage(blue)
        precondition(second >> 24 < 100 && (second >> 8) & 255 > 200 && second & 255 == 255)
        precondition(sampleImage(red) == first)
        let size = renderer.nsImage!.size()
        precondition(size.width == 72 && size.height == 32)
        renderer.scale = CGFloat(0)
        precondition(renderer.cgImage == nil)
        renderer.scale = CGFloat(.infinity)
        precondition(renderer.nsImage == nil)
        let content = Color.red.frame(minWidth: CGFloat(60), idealWidth: CGFloat(60), maxWidth: CGFloat(60),
                                      minHeight: CGFloat(20), idealHeight: CGFloat(20), maxHeight: CGFloat(20),
                                      alignment: .center)
        let natural = ImageRenderer(content: content)
        let image = natural.cgImage!
        precondition(CGImageGetWidth(image) == 60 && CGImageGetHeight(image) == 20)
        precondition(sampleImage(image) == first)
        let dimmed = ImageRenderer(content: content.visualEffect { effect, _ in effect.opacity(0.5) })
        let alpha = sampleImage(dimmed.cgImage!) & 255
        precondition(alpha == 127 || alpha == 128)
        print("ImageRenderer preserved intrinsic size, point size, scaled colors and half opacity")
    }
}
