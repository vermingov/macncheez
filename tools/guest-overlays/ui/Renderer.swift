// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestDrawing
import GuestPanels
import GuestPreferences
import SwiftUI

public protocol TextRenderer: Animatable {
    func draw(layout: Text.Layout, in context: inout GraphicsContext)
    func sizeThatFits(proposal: ProposedViewSize, text: TextProxy) -> CGSize
    var displayPadding: EdgeInsets { get }
}
extension TextRenderer {
    public func sizeThatFits(proposal: ProposedViewSize, text: TextProxy) -> CGSize {
        text.sizeThatFits(proposal)
    }
    public var displayPadding: EdgeInsets { EdgeInsets() }
}

private func limit(_ value: CGFloat?) -> Double {
    guard let n = value?.native, n.isFinite else { return 1e9 }
    return max(0, n)
}

extension TextProxy {
    // Replace the unfinished method on the guest's existing TextProxy.
    @_silgen_name("$s7SwiftUI9TextProxyV12sizeThatFitsySo6CGSizeVAA16ProposedViewSizeVF")
    public func measure(_ proposal: ProposedViewSize) -> CGSize {
        guard let string = text.storage else { return CGSize() }
        return layoutLines(string, CGSize(width: limit(proposal.width), height: limit(proposal.height)), nil, nil)
    }
}

// Context copies share only the drawing target. Retaining a context beyond
// its draw call must not retain an AppKit graphics port or draw into it later.
private final class Target {
    var port: UnsafeMutableRawPointer?
    init(_ port: UnsafeMutableRawPointer) { self.port = port }
}
private final class Paint {
    let target: Target
    let transform: CGAffineTransform
    let alpha: Double
    init(_ target: Target, transform: CGAffineTransform = CGAffineTransform(a: 1, b: 0, c: 0, d: 1, tx: 0, ty: 0),
         alpha: Double = 1) {
        self.target = target
        self.transform = transform
        self.alpha = alpha
    }
}
extension GraphicsContext {
    package static func withPort(_ context: UnsafeMutableRawPointer, _ render: (inout GraphicsContext) -> Void) {
        let target = Target(context)
        defer { target.port = nil }
        var graphics = GraphicsContext(guestStorage: Paint(target))
        render(&graphics)
    }
    public var opacity: Double {
        @_silgen_name("$s7SwiftUI15GraphicsContextV7opacitySdvg")
        get { (storage as? Paint)?.alpha ?? 1 }
        @_silgen_name("$s7SwiftUI15GraphicsContextV7opacitySdvs")
        set {
            guard let paint = storage as? Paint else { return }
            storage = Paint(paint.target, transform: paint.transform, alpha: max(0, min(1, newValue)))
        }
    }
    @_silgen_name("$s7SwiftUI15GraphicsContextV11concatenateyySo17CGAffineTransformVF")
    public mutating func concatenate(_ transform: CGAffineTransform) {
        guard let paint = storage as? Paint else { return }
        let combined = CGAffineTransformConcat(transform, paint.transform)
        storage = Paint(paint.target, transform: combined, alpha: paint.alpha)
    }
    @_silgen_name("$s7SwiftUI15GraphicsContextV7scaleBy1x1yy04CoreC07CGFloatV_AItF")
    public mutating func scaleBy(x: CGFloat, y: CGFloat) {
        concatenate(CGAffineTransform(a: x.native, b: 0, c: 0, d: y.native, tx: 0, ty: 0))
    }
    @_silgen_name("$s7SwiftUI15GraphicsContextV4draw_7optionsyAA4TextV6LayoutV4LineV_AI14DrawingOptionsVtF")
    public func draw(_ line: Text.Layout.Line, options: Text.Layout.DrawingOptions = []) {
        guard let paint = storage as? Paint, let port = paint.target.port else { return }
        let precise = options.contains(.disablesSubpixelQuantization)
        switch line.source {
        case let .ctLine(native, _):
            paintTextLine(port, native, line.origin, precise, paint.transform, paint.alpha)
        case .nsLine:
            guard let text = line.attributedString else { return }
            _ = layoutLines(text, CGSize(width: 1e9, height: 1e9), { native, _ in
                paintTextLine(port, native, line.origin, precise, paint.transform, paint.alpha)
            }, nil)
        }
    }
}

private enum RendererKey: EnvironmentKey {
    static var defaultValue: (any TextRenderer)? { nil }
}
extension EnvironmentValues {
    fileprivate var renderer: (any TextRenderer)? {
        get { self[RendererKey.self] }
        set { self[RendererKey.self] = newValue }
    }
}

public struct _TextRendererViewModifier<Renderer: TextRenderer>: ViewModifier {
    let renderer: Renderer
    public func body(content: _ViewModifier_Content<Self>) -> some View {
        content.environment(\.renderer, renderer)
    }
}
extension View {
    public func textRenderer<R: TextRenderer>(_ renderer: R) -> some View {
        modifier(_TextRendererViewModifier(renderer: renderer))
    }
}

extension Text: @retroactive UnaryView {
    public var body: Never { preconditionFailure("Text is a primitive view") }
    public static func _makeView(view: _GraphValue<Self>, inputs: _ViewInputs) -> _ViewOutputs {
        guard inputs.environment.value.renderer != nil else {
            return baseView(view: view, inputs: inputs)
        }
        // The adapter stores just this Text. Preserve the graph attribute
        // and its dependencies like OpenSwiftUI's NSViewRepresentable adapter.
        return RenderedText._makeView(view: view.unsafeBitCast(to: RenderedText.self), inputs: inputs)
    }
}

private struct RenderedText: NSViewRepresentable {
    let text: Text
    func makeNSView(context: NSViewRepresentableContext<Self>) -> DarlingDrawingSurface {
        DarlingDrawingSurface(frame: CGRect())
    }
    private func resolve(_ env: EnvironmentValues) -> NSAttributedString {
        text.resolveAttributedString(in: env, includeDefaultAttributes: true,
                                     options: .init(rawValue: 1 << 7), idiom: nil)
            ?? NSAttributedString(string: preferenceString(text._resolveText(in: env)))
    }
    func updateNSView(_ view: DarlingDrawingSurface, context: NSViewRepresentableContext<Self>) {
        let env = context.environment
        guard let renderer = env.renderer else { view.setPaint(nil); return }
        let string = resolve(env)
        view.setPaint { port, size in
            var lines: [Text.Layout.Line] = []
            var truncated = false
            _ = layoutLines(string, size, { line, origin in
                lines.append(.init(source: .ctLine(line as AnyObject, nil), origin: origin, drawingOptions: []))
            }, &truncated)
            let layout = Text.Layout(lines: lines, isTruncated: truncated, numberOfLines: lines.count)
            GraphicsContext.withPort(port) { renderer.draw(layout: layout, in: &$0) }
        }
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: DarlingDrawingSurface,
                      context: NSViewRepresentableContext<Self>) -> CGSize? {
        let env = context.environment
        guard let renderer = env.renderer else { return nil }
        let resolved = ResolvedStyledText.styledText(storage: resolve(env), stylePadding: EdgeInsets(),
            layoutProperties: TextLayoutProperties(env), archiveOptions: ArchivedViewInput.defaultValue,
            isCollapsible: false, features: .init(rawValue: 0), suffix: .none,
            attachments: .init(characterIndices: []), styles: [], transitions: [])
        return renderer.sizeThatFits(proposal: proposal, text: TextProxy(text: resolved))
    }
}
