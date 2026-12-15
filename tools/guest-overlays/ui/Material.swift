// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestDrawing
import GuestPanels
import SwiftUI

public struct MaterialActiveAppearance: Equatable, Sendable {
    private let override: Bool?
    public static var automatic: Self { Self(override: nil) }
    public static var active: Self { Self(override: true) }
    public static var inactive: Self { Self(override: false) }
    fileprivate func isActive(_ environment: EnvironmentValues) -> Bool {
        override ?? environment.windowAppearsActive
    }
}
private enum AppearanceKey: EnvironmentKey {
    static var defaultValue: MaterialActiveAppearance { .automatic }
}
extension EnvironmentValues {
    fileprivate var materialAppearance: MaterialActiveAppearance {
        get { self[AppearanceKey.self] }
        set { self[AppearanceKey.self] = newValue }
    }
}
extension Material {
    public static var bar: Material {
        @_silgen_name("$s7SwiftUI8MaterialV3barACvgZ")
        get { Material(id: .systemBars) }
    }
}

private struct SheetMaterial: NSViewRepresentable {
    let material: Material
    let active: Bool
    let dark: Bool
    func makeNSView(context: NSViewRepresentableContext<Self>) -> DarlingMaterialView {
        DarlingMaterialView(frame: CGRect())
    }
    func updateNSView(_ view: DarlingMaterialView, context: NSViewRepresentableContext<Self>) {
        let bar: Bool
        switch material.id {
        case .systemBars: bar = true
        default: bar = false
        }
        view.configureBar(bar, active: active, dark: dark)
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: DarlingMaterialView,
                      context: NSViewRepresentableContext<Self>) -> CGSize? {
        CGSize(width: proposal.width?.native ?? 0, height: proposal.height?.native ?? 0)
    }
}
private enum PresentationPaint: PreferenceKey {
    static var defaultValue: AnyView? { nil }
    static func reduce(value: inout AnyView?, nextValue: () -> AnyView?) {
        if let next = nextValue() { value = next }
    }
}
extension View {
    public func materialActiveAppearance(_ appearance: MaterialActiveAppearance) -> some View {
        environment(\.materialAppearance, appearance)
    }

    public func presentationBackground<S: ShapeStyle>(_ style: S) -> some View {
        EnvironmentReader { env in
            let paint: AnyView
            if let material = style as? Material {
                paint = AnyView(SheetMaterial(material: material,
                    active: env.materialAppearance.isActive(env), dark: env.colorScheme == .dark))
            } else if let color = style as? Color {
                paint = AnyView(color)
            } else {
                paint = AnyView(_ShapeView(shape: Rectangle(), style: style, fillStyle: FillStyle()))
            }
            return self.preference(key: PresentationPaint.self, value: paint)
        }
    }

    func presentationSurface() -> some View {
        backgroundPreferenceValue(PresentationPaint.self) { $0 }
    }
}

public struct Glass: Sendable {
    private init() {}
    public static var regular: Glass { Glass() }
}
private struct GlassLayer<S: Shape>: NSViewRepresentable {
    let shape: S
    let foreground: Bool
    func makeNSView(context: NSViewRepresentableContext<Self>) -> DarlingGlassSurface {
        DarlingGlassSurface(frame: CGRect())
    }
    func updateNSView(_ view: DarlingGlassSurface, context: NSViewRepresentableContext<Self>) {
        let dark = context.environment.colorScheme == .dark
        let opaque = context.environment.accessibilityReduceTransparency
        view.setPaint { port, size in
            let path = shape.path(in: CGRect(origin: CGPoint(), size: size))
            paintGlass(port, size, path.cgPath, dark, opaque, foreground)
        }
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: DarlingGlassSurface,
                      context: NSViewRepresentableContext<Self>) -> CGSize? {
        CGSize(width: proposal.width?.native ?? 0, height: proposal.height?.native ?? 0)
    }
}
extension View {
    public func glassEffect<S: Shape>(_ glass: Glass = .regular, in shape: S) -> some View {
        background(GlassLayer(shape: shape, foreground: false), alignment: .center)
            .overlay(GlassLayer(shape: shape, foreground: true), alignment: .center)
    }
}
