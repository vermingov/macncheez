// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestDrawing
import GuestPanels
import OpenAttributeGraph
import SwiftUI

// Context copies retain independent state. Only the live drawing target is
// shared, and is invalidated as soon as the renderer returns.
private final class Target {
    var port: UnsafeMutableRawPointer?
    let environment: EnvironmentValues
    init(_ port: UnsafeMutableRawPointer, _ environment: EnvironmentValues) {
        self.port = port
        self.environment = environment
    }
}
private struct Clip {
    let path: CGPath
    let transform: CGAffineTransform
    let style: FillStyle
    let inverse: Bool
}
private struct State {
    var transform = CGAffineTransform(a: 1, b: 0, c: 0, d: 1, tx: 0, ty: 0)
    var alpha = 1.0
    var clips: [Clip] = []
    var matrices: [Float] = []
}
private final class Paint {
    let target: Target
    let state: State
    init(_ target: Target, _ state: State = State()) {
        self.target = target
        self.state = state
    }
}

// Keep the one-reference layout of OpenSwiftUICore/Graphic/GraphicsContext.
// Declaring the nested types here also gives consumers the correct metadata
// for Shading, which is an empty struct in the pinned base.
@frozen public struct GraphicsContext {
    @usableFromInline internal var storage: AnyObject

    @frozen public struct ClipOptions: OptionSet {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }
        public static var inverse: Self { Self(rawValue: 1) }
    }

    package static func withPort(_ context: UnsafeMutableRawPointer, environment: EnvironmentValues,
                                 _ render: (inout GraphicsContext) -> Void) {
        let target = Target(context, environment)
        defer { target.port = nil }
        var graphics = GraphicsContext(storage: Paint(target))
        render(&graphics)
    }

    private mutating func updateState(_ change: (inout State) -> Void) {
        guard let paint = storage as? Paint else { return }
        var state = paint.state
        change(&state)
        storage = Paint(paint.target, state)
    }

    func drawOperation(_ operation: (UnsafeMutableRawPointer) -> Void) {
        guard let paint = storage as? Paint, let port = paint.target.port else { return }
        let state = paint.state
        canvasSave(port)
        defer { canvasRestore(port) }
        for clip in state.clips {
            canvasClip(port, clip.path, clip.transform, clip.style.isEOFilled, clip.inverse, clip.style.isAntialiased)
        }
        canvasDraw(port, state.transform, state.alpha, state.matrices, UInt(state.matrices.count / 20), operation)
    }

    public var opacity: Double {
        get { (storage as? Paint)?.state.alpha ?? 1 }
        set { updateState { $0.alpha = max(0, min(1, newValue)) } }
    }
    public mutating func concatenate(_ transform: CGAffineTransform) {
        updateState { $0.transform = CGAffineTransformConcat(transform, $0.transform) }
    }
    public mutating func clip(to path: Path, style: FillStyle = FillStyle(), options: ClipOptions = []) {
        updateState { state in
            state.clips.append(Clip(path: path.cgPath, transform: state.transform,
                                    style: style, inverse: options.contains(.inverse)))
        }
    }

    public struct ResolvedImage {
        fileprivate let source: Image.Resolved
        public var size: CGSize { source.size }
        public var baseline: CGFloat { source.baselineOffset }
    }
    private var environment: EnvironmentValues {
        (storage as? Paint)?.target.environment ?? EnvironmentValues()
    }
    public func resolve(_ image: Image) -> ResolvedImage {
        let context = ImageResolutionContext(environment: environment, textStyle: nil, transaction: .init())
        return ResolvedImage(source: image.resolve(in: context))
    }
    public func draw(_ image: ResolvedImage, in rect: CGRect, style: FillStyle = FillStyle()) {
        guard let bitmap = image.source.image.render(at: rect.size, prefersMask: false) else { return }
        drawOperation { canvasImage($0, bitmap, rect, style.isAntialiased) }
    }

    @frozen public struct FilterOptions: OptionSet {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }
    }
    public struct Filter {
        fileprivate let matrix: ColorMatrix
        public static func colorMatrix(_ matrix: ColorMatrix) -> Self { Self(matrix: matrix) }
    }
    public mutating func addFilter(_ filter: Filter, options: FilterOptions = []) {
        let m = filter.matrix
        updateState { state in
            state.matrices += [m.r1,m.r2,m.r3,m.r4,m.r5, m.g1,m.g2,m.g3,m.g4,m.g5,
                               m.b1,m.b2,m.b3,m.b4,m.b5, m.a1,m.a2,m.a3,m.a4,m.a5]
        }
    }

    @frozen public struct GradientOptions: OptionSet {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }
    }
    public struct Shading {
        fileprivate enum Source {
            case solid(Color)
            case gradient(Gradient, CGPoint, CGPoint, Double, Double, Bool)
        }
        fileprivate let source: Source
        public static func color(_ color: Color) -> Self { Self(source: .solid(color)) }
        public static func linearGradient(_ gradient: Gradient, startPoint: CGPoint, endPoint: CGPoint,
                                          options: GradientOptions = []) -> Self {
            Self(source: .gradient(gradient, startPoint, endPoint, 0, 0, false))
        }
        public static func radialGradient(_ gradient: Gradient, center: CGPoint,
                                          startRadius: CGFloat, endRadius: CGFloat,
                                          options: GradientOptions = []) -> Self {
            Self(source: .gradient(gradient, center, center, startRadius.native, endRadius.native, true))
        }
    }
    public func fill(_ path: Path, with shading: Shading, style: FillStyle = FillStyle()) {
        let env = environment
        func rgba(_ color: Color) -> [Double] {
            let c = color.resolve(in: env)
            return [Double(c.red), Double(c.green), Double(c.blue), Double(c.opacity)]
        }
        drawOperation { port in
            switch shading.source {
            case let .solid(color):
                canvasFill(port, path.cgPath, style.isEOFilled, style.isAntialiased, rgba(color))
            case let .gradient(gradient, start, end, r0, r1, radial):
                let stops = gradient.stops.filter { $0.location.native.isFinite }
                    .sorted { $0.location.native < $1.location.native }
                guard !stops.isEmpty else { return }
                let colors = stops.flatMap { rgba($0.color) }
                let locations = stops.map { max(0, min(1, $0.location.native)) }
                canvasGradient(port, path.cgPath, style.isEOFilled, style.isAntialiased,
                               colors, locations, UInt(stops.count), start, end, r0, r1, radial)
            }
        }
    }
}

public struct Canvas<Symbols: View>: View {
    public var isOpaque: Bool
    public var colorMode: ColorRenderingMode
    public var rendersAsynchronously: Bool
    public var renderer: (inout GraphicsContext, CGSize) -> Void
    public var body: some View { CanvasSurface(renderer: renderer) }
}
extension Canvas where Symbols == EmptyView {
    public init(opaque: Bool = false, colorMode: ColorRenderingMode = .nonLinear,
                rendersAsynchronously: Bool = false, renderer: @escaping (inout GraphicsContext, CGSize) -> Void) {
        self.isOpaque = opaque
        self.colorMode = colorMode
        self.rendersAsynchronously = rendersAsynchronously
        self.renderer = renderer
    }
}

private struct CanvasSurface: NSViewRepresentable {
    let renderer: (inout GraphicsContext, CGSize) -> Void
    func makeNSView(context: NSViewRepresentableContext<Self>) -> DarlingDrawingSurface {
        DarlingDrawingSurface(frame: CGRect())
    }
    func updateNSView(_ view: DarlingDrawingSurface, context: NSViewRepresentableContext<Self>) {
        let environment = context.environment
        view.setPaint { port, size in
            GraphicsContext.withPort(port, environment: environment) { renderer(&$0, size) }
        }
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: DarlingDrawingSurface,
                      context: NSViewRepresentableContext<Self>) -> CGSize? {
        CGSize(width: proposal.width?.native ?? 10, height: proposal.height?.native ?? 10)
    }
}
