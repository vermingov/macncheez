// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI
import UIAdditions

@main struct CheckGradient {
    static func main() {
        let values = EnvironmentValues()
        let style = AnyGradient(Gradient(colors: [.red, .blue]))
        let paint = style.resolve(in: values)
        precondition(paint.startPoint.y.native == 0 && paint.endPoint.y.native == 1)
        precondition(paint.gradient.stops.count == 2 && paint.gradient.stops.last?.color == .blue)
        precondition(style.fallbackColor(in: values, level: 0) == .red)
        let shades = Color.blue.gradient.resolve(in: values).gradient.stops
        precondition(shades.count == 3 && shades[1].color == .blue)
        precondition(shades[0].color != shades[2].color && shades[1].location.native == 0.5)
        let hdr = Color(Color.Resolved(linearRed: 4, linearGreen: 2, linearBlue: 0.25, opacity: 0.5))
        let mapped = hdr.headroom(4).resolve(in: values)
        precondition(mapped.linearRed == 1 && mapped.linearGreen == 0.5)
        precondition(mapped.linearBlue == 0.0625 && mapped.opacity == 0.5)
        precondition(hdr.headroom(nil).resolve(in: values).linearRed == 4)
        precondition(hdr.headroom(8).resolve(in: values).linearRed < mapped.linearRed)
        print("SwiftUI gradient directions, color stops and fallback through ShapeStyle passed")
    }
}
