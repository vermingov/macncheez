// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestPanels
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
    func updateNSView(_ button: NSPopUpButton, context: NSViewRepresentableContext<Self>) {
        configurePopup(button, preferenceString(title), buildMenu(title, content))
    }
}
