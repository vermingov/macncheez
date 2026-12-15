// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI

public struct AnyGradient: ShapeStyle {
    private let gradient: Gradient
    public init(_ gradient: Gradient) { self.gradient = gradient }

    public func resolve(in environment: EnvironmentValues) -> LinearGradient {
        LinearGradient(gradient: gradient, startPoint: .top, endPoint: .bottom)
    }
}

extension Color {
    // Preserve dynamic color providers through resolution. The API does
    // not specify numerical stops for a color's default gradient.
    public var gradient: AnyGradient {
        // A separate overlay normally emits an extension symbol. The
        // public SwiftUI property belongs directly to the Color type.
        @_silgen_name("$s7SwiftUI5ColorV8gradientAA11AnyGradientVvg")
        get {
            let light = mix(with: .white, by: 0.18, in: .perceptual)
            let dark = mix(with: .black, by: 0.08, in: .perceptual)
            return AnyGradient(Gradient(colors: [light, self, dark]))
        }
    }
}

// The bitmap backend is SDR. Preserve the environment-dependent color and
// apply a smooth shoulder to the upper quarter of the linear range. The
// shoulder has unit slope at its knee and maps the declared peak to white.
private struct HeadroomColor: ShapeStyle, Hashable {
    let source: Color
    let white: Double
    func resolve(in environment: EnvironmentValues) -> Color.Resolved {
        var c = source.resolve(in: environment)
        let peak = Double(max(c.linearRed, c.linearGreen, c.linearBlue))
        let knee = 0.75
        guard peak > knee, peak.isFinite else { return c }
        let x = min(peak, white) - knee
        let mapped = knee + x / (1 + x * (1 / (1 - knee) - 1 / (white - knee)))
        let ratio = Float(mapped / peak)
        c.linearRed *= ratio
        c.linearGreen *= ratio
        c.linearBlue *= ratio
        return c
    }
}
extension Color {
    public func headroom(_ headroom: Double?) -> Color {
        guard let white = headroom, white.isFinite, white > 1 else { return self }
        return Color(HeadroomColor(source: self, white: white))
    }
}
