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
        let light = mix(with: .white, by: 0.18, in: .perceptual)
        let dark = mix(with: .black, by: 0.08, in: .perceptual)
        return AnyGradient(Gradient(colors: [light, self, dark]))
    }
}
