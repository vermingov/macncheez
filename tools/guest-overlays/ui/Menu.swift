// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestPanels
import GuestLifecycle
import GuestPreferences
import OpenAttributeGraph
import SwiftUI

@_silgen_name("OAGSubgraphAddObserver")
private func observe(_ graph: UnsafeMutableRawPointer, _ action: @escaping () -> Void) -> Int

private protocol MenuEntry {
    func append(to menu: NSMenu)
}

private func appendView<V: View>(_ view: V, to menu: NSMenu) {
    if let entry = view as? any MenuEntry {
        entry.append(to: menu)
    } else {
        addMenuView(menu, NSHostingView(rootView: view))
    }
}

private func buildMenu<V: View>(_ title: String, _ view: V) -> NSMenu {
    let menu = createSubmenu(preferenceString(title))
    appendView(view, to: menu)
    return menu
}

extension TupleView: MenuEntry {
    fileprivate func append(to menu: NSMenu) {
        for child in Mirror(reflecting: value).children {
            if let view = child.value as? any View { appendView(view, to: menu) }
        }
    }
}
extension Divider: MenuEntry {
    fileprivate func append(to menu: NSMenu) { addMenuLine(menu) }
}
extension Text: MenuEntry {
    fileprivate func append(to menu: NSMenu) {
        addMenuText(menu, preferenceString(_resolveText(in: EnvironmentValues())))
    }
}
extension Button: MenuEntry {
    fileprivate func append(to menu: NSMenu) {
        guard let text = label as? Text else {
            addMenuView(menu, NSHostingView(rootView: self))
            return
        }
        let title = text._resolveText(in: EnvironmentValues())
        addMenuButton(menu, preferenceString(title), action)
    }
}

public struct CommandMenu<Content: View>: Commands {
    private let title: String
    private let placement: CommandGroupPlacement
    private let content: Content
    private let registration = DarlingMenuRegistration()

    public init(_ titleKey: LocalizedStringKey, content: () -> Content) {
        let label = Text(titleKey, tableName: nil, bundle: nil, comment: nil)
        title = label._resolveText(in: EnvironmentValues())
        placement = CommandGroupPlacement(title)
        self.content = content()
    }

    private func install() {
        performMenuUpdate {
            installCommand(registration, preferenceString(title), buildMenu(title, content))
        }
    }

    public func _resolve(into resolved: inout _ResolvedCommands) {
        let key = CommandGroupPlacementBox(placement: placement)
        if resolved.storage[key] == nil { resolved.topLevelCommands.append(key) }
        let result = CommandAccumulator.Result(viewContent: AnyView(content))
        resolved.storage[key] = CommandAccumulator(result: result, updatedPlacements: [key])
        install()
    }

    private var operation: CommandOperation {
        var op = CommandOperation(mutation: .topLevel, placement: placement, content: content)
        op.resolver = { _, resolved in _resolve(into: &resolved) }
        return op
    }

    public var body: some Commands {
        var group = CommandGroup(after: placement) { content }
        group.change = operation
        return group
    }

    public static func _makeCommands(content: _GraphValue<Self>, inputs: _CommandsInputs) -> _CommandsOutputs {
        let value = content.value.value
        let item = CommandsList.Item(value: .operation(value.operation), version: .init(forUpdate: ()))
        var outputs = PreferencesOutputs()
        outputs.commandsList = Attribute(value: CommandsList(items: [item]))
        // The current scene host creates the command graph but doesn't
        // consume the preference on AppKit. Install at graph creation too.
        if let graph = OAGSubgraphGetCurrent() {
            _ = observe(graph) { [registration = value.registration] in
                performMenuUpdate { registration.remove() }
            }
        }
        value.install()
        return _CommandsOutputs(preferences: outputs)
    }
}

public struct Menu<Label: View, Content: View>: View, MenuEntry {
    private let title: String
    private let content: Content
    @_silgen_name("$s7SwiftUI4MenuV_7contentACyAA4TextVq_Gqd___q_yXEtcAFRszSyRd__lufC")
    public init<S: StringProtocol>(_ title: S, content: () -> Content) where Label == Text {
        self.title = String(title)
        self.content = content()
    }
    fileprivate func append(to menu: NSMenu) {
        addMenuChild(menu, preferenceString(title), buildMenu(title, content))
    }
    public var body: some View { MenuControl(title: title, content: content) }
}

private struct MenuControl<Content: View>: NSViewRepresentable {
    let title: String
    let content: Content
    func makeNSView(context: NSViewRepresentableContext<Self>) -> NSPopUpButton {
        let button = NSPopUpButton(frame: CGRect(), pullsDown: 1)
        updateNSView(button, context: context)
        return button
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSPopUpButton,
                      context: NSViewRepresentableContext<Self>) -> CGSize? {
        let sizing = context.environment.buttonSizing
        guard sizing != .automatic else { return nil }
        var size = nsView.intrinsicContentSize()
        if sizing == .flexible, let width = proposal.width?.native, width.isFinite {
            size.width = max(0, width)
        }
        return size
    }
    func updateNSView(_ button: NSPopUpButton, context: NSViewRepresentableContext<Self>) {
        configurePopup(button, preferenceString(title), buildMenu(title, content))
    }
}

// The older OpenSwiftUI builder is an enum. Newer clients call the struct
// entry point for the same single-scene identity operation.
public struct SceneBuilder {
    public static func buildBlock<Content: Scene>(_ content: Content) -> Content { content }
}

public struct MenuBarExtra<Label: View, Content: View>: Scene {
    private let title: String
    private let inserted: Binding<Bool>
    private let content: Content
    package let registration = DarlingStatusRegistration()

    public var body: Never { preconditionFailure("MenuBarExtra is a primitive scene") }

    public static func _makeScene(scene: _GraphValue<Self>, inputs: _SceneInputs) -> _SceneOutputs {
        prepareMenuLifecycle(AppDelegate.self) {
            AppGraph.shared?.rootSceneList?.items.isEmpty == false
        }
        let value = scene.value.value
        let registration = value.registration
        if let graph = OAGSubgraphGetCurrent() {
            _ = observe(graph) { performMenuUpdate { registration.remove() } }
        }
        performMenuUpdate {
            let binding = value.inserted
            configureStatus(registration, preferenceString(value.title), buildMenu(value.title, value.content)) {
                binding.wrappedValue
            }
        }
        return _SceneOutputs()
    }
}

extension MenuBarExtra where Label == Text {
    @_silgen_name("$s7SwiftUI12MenuBarExtraVA2A4TextVRszrlE_10isInserted7contentACyAEq_GAA18LocalizedStringKeyV_AA7BindingVySbGq_yXEtcfC")
    public init(_ titleKey: LocalizedStringKey, isInserted: Binding<Bool>, content: () -> Content) {
        let label = Text(titleKey, tableName: nil, bundle: nil, comment: nil)
        title = label._resolveText(in: EnvironmentValues())
        inserted = isInserted
        self.content = content()
    }
}

extension EmptyView: MenuEntry {
    fileprivate func append(to menu: NSMenu) {}
}
extension Optional: MenuEntry where Wrapped: View {
    fileprivate func append(to menu: NSMenu) {
        if let value = self { appendView(value, to: menu) }
    }
}

private struct ContextMenu<Label: View, Items: View>: NSViewRepresentable {
    let label: Label
    let items: Items
    func makeNSView(context: NSViewRepresentableContext<Self>) -> NSHostingView<Label> {
        NSHostingView(rootView: label)
    }
    func updateNSView(_ host: NSHostingView<Label>, context: NSViewRepresentableContext<Self>) {
        host.rootView = label
        let menu = buildMenu("", items)
        host.setMenu(menu.numberOfItems() > 0 && context.environment.isEnabled ? menu : nil)
    }
    static func dismantleNSView(_ host: NSHostingView<Label>, coordinator: ()) {
        host.setMenu(nil)
    }
}
extension View {
    public func contextMenu<Items: View>(menuItems: () -> Items) -> some View {
        let items = menuItems()
        return EnvironmentReader { env in
            ContextMenu(label: self.transformEnvironment(\.self) { $0 = env }, items: items)
        }
    }
}
