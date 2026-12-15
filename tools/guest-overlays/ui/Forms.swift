// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import SwiftUI

public protocol FormStyle {
    associatedtype Body: View
    typealias Configuration = FormStyleConfiguration
    func makeBody(configuration: Configuration) -> Body
}
public struct FormStyleConfiguration {
    public struct Content: View {
        fileprivate let rows: AnyView
        public var body: some View { rows }
    }
    public let content: Content
}

private struct FieldStyle: LabeledContentStyle {
    func makeBody(configuration: Configuration) -> some View {
        GridRow {
            TupleView((configuration.label.gridColumnAlignment(.trailing),
                       configuration.content.gridColumnAlignment(.leading)))
        }
    }
}

private struct Fields<Content: View>: View {
    let content: Content
    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: CGFloat(10), verticalSpacing: CGFloat(8)) {
            content.labeledContentStyle(FieldStyle())
        }
    }
}
private enum GroupedKey: EnvironmentKey {
    static var defaultValue: Bool { false }
}
private enum FormStyleKey: EnvironmentKey {
    static var defaultValue: any FormStyle { ColumnsFormStyle() }
}
extension EnvironmentValues {
    fileprivate var formPresentation: any FormStyle {
        get { self[FormStyleKey.self] }
        set { self[FormStyleKey.self] = newValue }
    }
    fileprivate var groupedSections: Bool {
        get { self[GroupedKey.self] }
        set { self[GroupedKey.self] = newValue }
    }
}
extension View {
    public func formStyle<S: FormStyle>(_ style: S) -> some View {
        environment(\.formPresentation, style)
    }
}
public struct ColumnsFormStyle: FormStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View {
        configuration.content.environment(\.groupedSections, false)
    }
}
public struct GroupedFormStyle: FormStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View {
        ScrollView {
            configuration.content.environment(\.groupedSections, true).padding(CGFloat(12))
        }.withStandardScrollBackground()
    }
}
extension FormStyle where Self == ColumnsFormStyle {
    public static var columns: ColumnsFormStyle { ColumnsFormStyle() }
}
extension FormStyle where Self == GroupedFormStyle {
    public static var grouped: GroupedFormStyle { GroupedFormStyle() }
}
private func buildForm<S: FormStyle>(_ style: S, rows: AnyView) -> AnyView {
    let configuration = FormStyleConfiguration(content: .init(rows: rows))
    return AnyView(style.makeBody(configuration: configuration))
}
public struct Form<Content: View>: View {
    private let content: Content
    public init(content: () -> Content) { self.content = content() }
    public var body: some View {
        EnvironmentReader { env in
            buildForm(env.formPresentation, rows: AnyView(Fields(content: content)))
        }
    }
}

public struct Section<Parent, Content, Footer> {
    private let header: Parent
    private let content: Content
    private let footer: Footer
}
extension Section: View where Parent: View, Content: View, Footer: View {
    public init(content: () -> Content, header: () -> Parent, footer: () -> Footer) {
        self.init(header: header(), content: content(), footer: footer())
    }
    public var body: some View {
        EnvironmentReader { env in
            let rows = Fields(content: content)
            let group = env.groupedSections
                ? AnyView(rows.padding(CGFloat(10)).background(Color.black.opacity(0.06), alignment: .center))
                : AnyView(rows)
            return Grid(alignment: .leading, verticalSpacing: CGFloat(6)) {
                TupleView((header, group, footer))
            }
        }
    }
}
extension Section where Parent: View, Content: View, Footer == EmptyView {
    public init(header: Parent, content: () -> Content) {
        self.init(header: header, content: content(), footer: EmptyView())
    }
}
extension Section where Parent == EmptyView, Content: View, Footer: View {
    public init(footer: Footer, content: () -> Content) {
        self.init(header: EmptyView(), content: content(), footer: footer)
    }
}
extension Section where Parent == Text, Content: View, Footer == EmptyView {
    @_silgen_name("$s7SwiftUI7SectionVA2A4TextVRszAA4ViewR_AA05EmptyE0VRs0_rlE_7contentACyAEq_AHGAA18LocalizedStringKeyV_q_yXEtcfC")
    public init(_ title: LocalizedStringKey, content: () -> Content) {
        self.init(header: Text(title, tableName: nil, bundle: nil, comment: nil), content: content)
    }
}

public struct GroupBox<Label: View, Content: View>: View {
    private let label: Label
    private let content: Content
    public init(content: () -> Content, label: () -> Label) {
        self.label = label()
        self.content = content()
    }
    public var body: some View {
        EnvironmentReader { env in
            let tint = env.colorScheme == .dark ? Color.white.opacity(0.09) : Color.black.opacity(0.055)
            return Grid(alignment: .leading, verticalSpacing: CGFloat(6)) {
                TupleView((label, content))
            }.padding(CGFloat(10)).background(tint, alignment: .center)
        }
    }
}
extension GroupBox where Label == Text {
    @_silgen_name("$s7SwiftUI8GroupBoxVA2A4TextVRszrlE_7contentACyAEq_GAA18LocalizedStringKeyV_q_yXEtcfC")
    public init(_ titleKey: LocalizedStringKey, content: () -> Content) {
        self.init(content: content) { Text(titleKey, tableName: nil, bundle: nil, comment: nil) }
    }
}
