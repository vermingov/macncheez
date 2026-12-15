// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import SwiftUI

public struct ButtonBorderShape: Equatable, Sendable {
    fileprivate var capsuleEnds = false
    public static var automatic: Self { Self() }
    public static var capsule: Self { Self(capsuleEnds: true) }
}
private enum BorderKey: EnvironmentKey {
    static var defaultValue: ButtonBorderShape { .automatic }
}
private enum StyleKey: EnvironmentKey {
    static var defaultValue: (any PrimitiveButtonStyle)? { nil }
}
extension EnvironmentValues {
    public var _buttonBorderShape: ButtonBorderShape {
        @_silgen_name("$s7SwiftUI17EnvironmentValuesV18_buttonBorderShapeAA06ButtonfG0Vvg")
        get { self[BorderKey.self] }
        @_silgen_name("$s7SwiftUI17EnvironmentValuesV18_buttonBorderShapeAA06ButtonfG0Vvs")
        set { self[BorderKey.self] = newValue }
    }
    fileprivate var primitiveStyle: (any PrimitiveButtonStyle)? {
        get { self[StyleKey.self] }
        set { self[StyleKey.self] = newValue }
    }
}

extension View {
    public func buttonStyle<S: PrimitiveButtonStyle>(_ style: S) -> some View {
        environment(\.primitiveStyle, style)
    }
    public func buttonBorderShape(_ shape: ButtonBorderShape) -> some View {
        environment(\._buttonBorderShape, shape)
    }
}

private enum Appearance {
    case plain, link, bordered, prominent, glass
    func body(_ configuration: PrimitiveButtonStyleConfiguration) -> some View {
        EnvironmentReader { env in
            let tint = configuration.role == .destructive ? Color.red : (env.tintColor ?? env.accentColor ?? .blue)
            let label = configuration.label
            let face: AnyView
            switch self {
            case .plain: face = AnyView(label)
            case .link: face = AnyView(label.foregroundColor(tint).pointerStyle(.link))
            case .bordered, .prominent, .glass:
                let color = self == .bordered ? Color.black.opacity(0.13) : tint
                let background = Canvas { context, size in
                    let radius = env._buttonBorderShape.capsuleEnds ? min(size.width, size.height) / 2 : 5
                    let bounds = CGRect(origin: CGPoint(), size: size)
                    let path = Path(roundedRect: bounds, cornerRadius: CGFloat(radius), style: .circular)
                    context.fill(path, with: .color(color))
                    if self == .glass {
                        let sheen = Gradient(colors: [Color.white.opacity(0.34), Color.white.opacity(0)])
                        context.fill(path, with: .linearGradient(sheen, startPoint: CGPoint(),
                                     endPoint: CGPoint(x: 0, y: size.height)))
                    }
                }
                let foreground = self == .bordered ? nil : Color.white
                face = AnyView(label.foregroundColor(foreground).padding(CGFloat(6))
                               .background(background, alignment: .center))
            }
            return face.onTapGesture(count: 1) {
                if env.isEnabled { configuration.trigger() }
            }
        }
    }
}

public struct LinkButtonStyle: PrimitiveButtonStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View { Appearance.link.body(configuration) }
}
public struct DefaultButtonStyle: PrimitiveButtonStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View { Appearance.bordered.body(configuration) }
}
public struct BorderedButtonStyle: PrimitiveButtonStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View { Appearance.bordered.body(configuration) }
}
public struct GlassProminentButtonStyle: PrimitiveButtonStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View { Appearance.glass.body(configuration) }
}

private func styled<S: PrimitiveButtonStyle>(_ style: S, _ configuration: PrimitiveButtonStyleConfiguration) -> AnyView {
    // The pinned plain and borderless implementations trap, and the prominent
    // implementation only returns the label. Supply their missing tap handling.
    switch style {
    case is PlainButtonStyle, is BorderlessButtonStyle: return AnyView(Appearance.plain.body(configuration))
    case is BorderedProminentButtonStyle: return AnyView(Appearance.prominent.body(configuration))
    default: return AnyView(style.makeBody(configuration: configuration))
    }
}

// The base Button stores only a closure and label. Keep the role with the
// view value so copies and style changes preserve the original configuration.
public struct Button<Label: View>: View {
    let role: ButtonRole?
    let action: () -> Void
    let label: Label

    public init(action: @escaping () -> Void, label: () -> Label) {
        self.init(role: nil, action: action, label: label)
    }
    public init(role: ButtonRole?, action: @escaping () -> Void, label: () -> Label) {
        self.role = role
        self.action = action
        self.label = label()
    }

    public var body: some View {
        EnvironmentReader { env in
            let configuration = PrimitiveButtonStyleConfiguration(role: role, action: action)
            let face: AnyView
            if let style = env.primitiveStyle {
                face = styled(style, configuration)
            } else {
                face = AnyView(Appearance.plain.body(configuration))
            }
            return face.viewAlias(PrimitiveButtonStyleConfiguration.Label.self) { label }
        }
    }
}
extension Button where Label == Text {
    @_silgen_name("$s7SwiftUI6ButtonVA2A4TextVRszrlE_6actionACyAEGAA18LocalizedStringKeyV_yyctcfC")
    public init(_ titleKey: LocalizedStringKey, action: @escaping () -> Void) {
        self.init(action: action) { Text(titleKey, tableName: nil, bundle: nil, comment: nil) }
    }
    @_silgen_name("$s7SwiftUI6ButtonVA2A4TextVRszrlE_6actionACyAEGqd___yyctcSyRd__lufC")
    public init<S: StringProtocol>(_ title: S, action: @escaping () -> Void) {
        self.init(action: action) { Text(verbatim: String(title)) }
    }
    @_silgen_name("$s7SwiftUI6ButtonVA2A4TextVRszrlE_4role6actionACyAEGqd___AA0C4RoleVSgyyctcSyRd__lufC")
    public init<S: StringProtocol>(_ title: S, role: ButtonRole?, action: @escaping () -> Void) {
        self.init(role: role, action: action) { Text(verbatim: String(title)) }
    }
}
