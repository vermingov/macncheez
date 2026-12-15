// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import SwiftUI

private enum LabelArrangement: EnvironmentKey {
    case inline, stacked, icon
    static var defaultValue: Self { .inline }
}
extension EnvironmentValues {
    fileprivate var arrangement: LabelArrangement {
        get { self[LabelArrangement.self] }
        set { self[LabelArrangement.self] = newValue }
    }
}
extension View {
    public func labelStyle<S: LabelStyle>(_ style: S) -> some View {
        environment(\.arrangement, style is IconOnlyLabelStyle ? .icon : .inline)
    }
}

public struct Label<Title: View, Icon: View>: View {
    private let title: Title
    private let icon: Icon

    public init(title: () -> Title, icon: () -> Icon) {
        self.title = title()
        self.icon = icon()
    }
    public var body: some View {
        EnvironmentReader { env -> AnyView in
            switch env.arrangement {
            case .icon:
                if let text = title as? Text { return AnyView(icon.accessibilityLabel(text)) }
                return AnyView(icon)
            case .inline:
                return AnyView(Grid(horizontalSpacing: CGFloat(6)) {
                    GridRow { TupleView((icon, title)) }
                })
            case .stacked:
                return AnyView(Grid(verticalSpacing: CGFloat(6)) { TupleView((icon, title)) })
            }
        }
    }
}
extension Label where Title == Text, Icon == Image {
    @_silgen_name("$s7SwiftUI5LabelVA2A4TextVRszAA5ImageVRs_rlE_06systemE0ACyAeGGAA18LocalizedStringKeyV_SStcfC")
    public init(_ titleKey: LocalizedStringKey, systemImage: String) {
        self.init(title: { Text(titleKey, tableName: nil, bundle: nil, comment: nil) },
                  icon: { Image(systemName: systemImage) })
    }
    @_silgen_name("$s7SwiftUI5LabelVA2A4TextVRszAA5ImageVRs_rlE_06systemE0ACyAeGGqd___SStcSyRd__lufC")
    public init<S: StringProtocol>(_ title: S, systemImage: String) {
        self.init(title: { Text(verbatim: String(title)) }, icon: { Image(systemName: systemImage) })
    }
}

public struct ContentUnavailableView<Label: View, Description: View, Actions: View>: View {
    private let label: Label
    private let description: Description
    private let actions: Actions

    public init(label: () -> Label, description: () -> Description, actions: () -> Actions) {
        self.label = label()
        self.description = description()
        self.actions = actions()
    }

    public var body: some View {
        Grid(verticalSpacing: CGFloat(10)) {
            TupleView((label.environment(\.arrangement, .stacked), description, actions))
        }
        .frame(minWidth: CGFloat(0), idealWidth: nil, maxWidth: CGFloat(.infinity),
               minHeight: CGFloat(0), idealHeight: nil, maxHeight: CGFloat(.infinity),
               alignment: .center)
    }
}
extension ContentUnavailableView where Label == UIAdditions.Label<Text, Image>, Description == Text?, Actions == EmptyView {
    @_silgen_name("$s7SwiftUI22ContentUnavailableViewVA2A5LabelVyAA4TextVAA5ImageVGRszAGSgRs_AA05EmptyE0VRs0_rlE_06systemH011descriptionACyAjkMGAA18LocalizedStringKeyV_SSAKtcfC")
    public init(_ titleKey: LocalizedStringKey, systemImage: String, description: Text? = nil) {
        self.init(label: { Label(titleKey, systemImage: systemImage) },
                  description: { description }, actions: { EmptyView() })
    }
}
