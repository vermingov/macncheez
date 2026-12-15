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

extension GraphicsContext {
    public mutating func scaleBy(x: CGFloat, y: CGFloat) {
        concatenate(CGAffineTransform(a: x.native, b: 0, c: 0, d: y.native, tx: 0, ty: 0))
    }
    public func draw(_ line: Text.Layout.Line, options: Text.Layout.DrawingOptions = []) {
        let precise = options.contains(.disablesSubpixelQuantization)
        drawOperation { port in
            switch line.source {
            case let .ctLine(native, _):
                paintTextLine(port, native, line.origin, precise)
            case .nsLine:
                guard let text = line.attributedString else { return }
                _ = layoutLines(text, CGSize(width: 1e9, height: 1e9), { native, _ in
                    paintTextLine(port, native, line.origin, precise)
                }, nil)
            }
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

public protocol TextSelectability {}
public struct EnabledTextSelectability: TextSelectability {
    public init() {}
}
public struct DisabledTextSelectability: TextSelectability {
    public init() {}
}
extension TextSelectability where Self == EnabledTextSelectability {
    public static var enabled: Self { Self() }
}
extension TextSelectability where Self == DisabledTextSelectability {
    public static var disabled: Self { Self() }
}
private enum SelectionKey: EnvironmentKey {
    static var defaultValue: Bool { false }
}
extension EnvironmentValues {
    fileprivate var selectable: Bool {
        get { self[SelectionKey.self] }
        set { self[SelectionKey.self] = newValue }
    }
}
extension View {
    public func textSelection<S: TextSelectability>(_ selectability: S) -> some View {
        environment(\.selectable, selectability is EnabledTextSelectability)
    }
}

private extension Text {
    func resolve(_ env: EnvironmentValues) -> NSAttributedString {
        resolveAttributedString(in: env, includeDefaultAttributes: true,
                                     options: .init(rawValue: 1 << 7), idiom: nil)
            ?? NSAttributedString(string: preferenceString(_resolveText(in: env)))
    }
}

private struct SelectableText: NSViewRepresentable {
    let text: Text
    func makeNSView(context: NSViewRepresentableContext<Self>) -> DarlingSelectableText {
        DarlingSelectableText(frame: CGRect())
    }
    func updateNSView(_ view: DarlingSelectableText, context: NSViewRepresentableContext<Self>) {
        view.display(text.resolve(context.environment))
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: DarlingSelectableText,
                      context: NSViewRepresentableContext<Self>) -> CGSize? {
        let bounds = CGSize(width: limit(proposal.width), height: limit(proposal.height))
        let size = layoutLines(text.resolve(context.environment), bounds, nil, nil)
        return CGSize(width: size.width.rounded(.up), height: size.height.rounded(.up))
    }
}

extension Text: @retroactive UnaryView {
    public var body: Never { preconditionFailure("Text is a primitive view") }
    public static func _makeView(view: _GraphValue<Self>, inputs: _ViewInputs) -> _ViewOutputs {
        if inputs.environment.value.exposeText {
            return AccessibleText._makeView(view: view.unsafeBitCast(to: AccessibleText.self), inputs: inputs)
        }
        guard inputs.environment.value.renderer != nil else {
            if inputs.environment.value.selectable {
                return SelectableText._makeView(view: view.unsafeBitCast(to: SelectableText.self), inputs: inputs)
            }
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
    func updateNSView(_ view: DarlingDrawingSurface, context: NSViewRepresentableContext<Self>) {
        let env = context.environment
        guard let renderer = env.renderer else { view.setPaint(nil); return }
        let string = text.resolve(env)
        view.setPaint { port, size in
            var lines: [Text.Layout.Line] = []
            var truncated = false
            _ = layoutLines(string, size, { line, origin in
                lines.append(.init(source: .ctLine(line as AnyObject, nil), origin: origin, drawingOptions: []))
            }, &truncated)
            let layout = Text.Layout(lines: lines, isTruncated: truncated, numberOfLines: lines.count)
            GraphicsContext.withPort(port, environment: env) { renderer.draw(layout: layout, in: &$0) }
        }
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: DarlingDrawingSurface,
                      context: NSViewRepresentableContext<Self>) -> CGSize? {
        let env = context.environment
        guard let renderer = env.renderer else { return nil }
        let resolved = ResolvedStyledText.styledText(storage: text.resolve(env), stylePadding: EdgeInsets(),
            layoutProperties: TextLayoutProperties(env), archiveOptions: ArchivedViewInput.defaultValue,
            isCollapsible: false, features: .init(rawValue: 0), suffix: .none,
            attachments: .init(characterIndices: []), styles: [], transitions: [])
        return renderer.sizeThatFits(proposal: proposal, text: TextProxy(text: resolved))
    }
}

extension Font {
    public struct Resolved {
        fileprivate let native: AnyObject
        public var pointSize: CGFloat { CGFloat(CTFontGetSize(native)) }
    }

    public func resolve(in context: Context) -> Resolved {
        Resolved(native: platformFont(in: context))
    }
}
