// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestPanels
import GuestDrawing
import GuestRendererTest
import SwiftUI
import UIAdditions

private final class Results {
    var lines = 0
    var measurements = 0
    var opacity = 1.0
}
private struct Renderer: TextRenderer {
    typealias AnimatableData = EmptyAnimatableData
    let results: Results
    func sizeThatFits(proposal: ProposedViewSize, text: TextProxy) -> CGSize {
        results.measurements += 1
        let size = text.sizeThatFits(proposal)
        return CGSize(width: max(1, size.width.rounded(.up)), height: max(1, size.height.rounded(.up)))
    }
    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        results.lines = layout.endIndex
        var copy = context
        copy.opacity = results.opacity
        copy.scaleBy(x: CGFloat(1), y: CGFloat(1))
        precondition(context.opacity == 1)
        for index in layout.startIndex..<layout.endIndex {
            copy.draw(layout[index], options: .disablesSubpixelQuantization)
        }
    }
}

@main struct CheckRenderer {
    static func main() {
        initializeApp()
        let fontContext = EnvironmentValues().fontResolutionContext
        let small = Font.system(size: CGFloat(11), weight: nil, design: nil).resolve(in: fontContext)
        let large = Font.system(size: CGFloat(28), weight: nil, design: nil).resolve(in: fontContext)
        precondition(small.pointSize.native == 11 && large.pointSize.native == 28)
        precondition(Font.body.resolve(in: fontContext).pointSize.native > 0)
        print("Resolved SwiftUI body and explicit font sizes against Core Text")
        let results = Results()
        let text = Text(verbatim: "Darling\nCafé")
        let ordinary = NSHostingView(rootView: text)
        ordinary.frame = CGRect(origin: CGPoint(), size: CGSize(width: 240, height: 120))
        let original = attachPanel(ordinary)
        defer { withExtendedLifetime(original) {} }
        ordinary.layout()
        precondition(findChild(ordinary, DarlingDrawingSurface.self) == nil)
        let group = TupleView((text, Text(verbatim: "Nested")))
        let host = NSHostingView(rootView: group.textRenderer(Renderer(results: results)))
        host.frame = CGRect(origin: CGPoint(), size: CGSize(width: 240, height: 120))
        let window = attachPanel(host)
        defer { withExtendedLifetime(window) {} }
        host.layout()
        guard let surface = findChild(host, DarlingDrawingSurface.self) as? DarlingDrawingSurface else {
            preconditionFailure("missing custom rendering surface")
        }
        precondition(results.measurements > 0)
        precondition(surface.frame.size.width > 0 && surface.frame.size.height > 0)
        let pixels = drawPixels(surface)
        precondition(pixels > 0 && results.lines == 2)
        results.opacity = 0
        precondition(drawPixels(surface) == 0)
        results.opacity = 1
        let single = NSHostingView(rootView: text.textRenderer(Renderer(results: results)))
        single.frame = host.frame
        let singleWindow = attachPanel(single)
        defer { withExtendedLifetime(singleWindow) {} }
        single.layout()
        let child = findChild(single, DarlingDrawingSurface.self) as! DarlingDrawingSurface
        precondition(drawPixels(child) == pixels && results.lines == 2)
        print("SwiftUI custom renderer measured two Core Text lines and drew \(pixels) pixels with opacity control")
    }
}
