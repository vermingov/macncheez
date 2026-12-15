// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestDrawing
import GuestPanels
import SwiftUI

public final class ImageRenderer<Content: View> {
    public var content: Content
    public var proposedSize = ProposedViewSize(width: nil, height: nil)
    public var scale = CGFloat(1)

    public init(content: Content) { self.content = content }

    private func render() -> (CGImage, CGSize)? {
        let host = NSHostingView(rootView: content)
        let size = host.intrinsicContentSize()
        let points = CGSize(width: proposedSize.width?.native ?? size.width,
                            height: proposedSize.height?.native ?? size.height)
        guard let image = copyViewImage(host, points, scale.native) else { return nil }
        return (image, points)
    }

    public var cgImage: CGImage? { render()?.0 }
    public var nsImage: NSImage? {
        guard let (image, points) = render() else { return nil }
        return NSImage(cgImage: image, size: points)
    }
}

extension Image {
    public init(systemName: String) {
        if let bitmap = systemName.withCString({ copyDesktopSymbol($0) }) {
            self = Image(decorative: bitmap, scale: CGFloat(2), orientation: .up).renderingMode(.template)
        } else {
            self.init(systemName: systemName, variableValue: nil)
        }
    }
}
