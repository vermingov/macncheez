// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestPanels
import GuestPreferences
import GuestMenuTest
import OpenAttributeGraph
import SwiftUI
import UIAdditions

@_silgen_name("OAGSubgraphAddObserver")
private func observe(_ graph: UnsafeMutableRawPointer, _ action: @escaping () -> Void) -> Int

private func makeList<T: Commands>(_ menu: T) -> CommandsList {
    let keys = Attribute(value: PreferenceKeys())
    let inputs = _CommandsInputs(base: .invalid, preferences: PreferencesInputs(hostKeys: keys))
    let source = _GraphValue(Attribute(value: menu))
    return T._makeCommands(content: source, inputs: inputs).preferences.commandsList!.value
}

private func mountScene<S: Scene>(_ scene: S) {
    let keys = Attribute(value: PreferenceKeys())
    let inputs = _SceneInputs(base: .invalid, preferences: PreferencesInputs(hostKeys: keys))
    _ = S._makeScene(scene: _GraphValue(Attribute(value: scene)), inputs: inputs)
}

private func checkStatusMenu() {
    var inserted = false, hits = 0
    let visible = Binding(get: { inserted }, set: { inserted = $0 })
    let scene = SceneBuilder.buildBlock(MenuBarExtra(LocalizedStringKey(stringLiteral: "Status"),
                                                     isInserted: visible) {
        Button(action: { hits += 1 }) { Text(verbatim: "Next") }
    })
    precondition(!hasStatusItems())
    withCommandGraph {
        mountScene(scene)
        precondition(!hasStatusItems())
        inserted = true
        refreshApplication()
        guard let item = scene.registration.item(), let commands = item.menu() else {
            preconditionFailure("no status menu")
        }
        refreshApplication()
        precondition(hasStatusItems() && scene.registration.item() === item)
        precondition(commandIndex(commands, preferenceString("Next")) == 0)
        chooseCommand(commands, 0)
        precondition(hits == 1)
        inserted = false
        refreshApplication()
        precondition(!hasStatusItems())
        inserted = true
        refreshApplication()
        precondition(hasStatusItems())
    }
    precondition(!hasStatusItems())
    print("SwiftUI status scene insertion, action, binding updates and teardown passed")
}

private struct LabelProbe: NSViewRepresentable {
    let native: NSView
    func makeNSView(context: NSViewRepresentableContext<Self>) -> NSView { native }
    func updateNSView(_ view: NSView, context: NSViewRepresentableContext<Self>) {}
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSView,
                      context: NSViewRepresentableContext<Self>) -> CGSize? {
        CGSize(width: proposal.width?.native ?? 40, height: 18)
    }
}

private func checkRenderHandler() {
    let graph = OAGGraphCreate()!
    defer {
        OAGGraphInvalidate(graph)
        CFRelease(graph)
    }
    var order: [Int] = []
    UnsafeRawPointer(graph).withMainThreadHandler({ run in
        order.append(1)
        run()
        order.append(3)
    }, do: { order.append(2) })
    precondition(order == [1, 2, 3])
}

private func checkButton() {
    let native = NSView(frame: CGRect())
    let label = LabelProbe(native: native)
    let button = Button(action: {}) { label }.buttonSizing(.flexible)
    let host = NSHostingView(rootView: button)
    host.frame = CGRect(origin: CGPoint(), size: CGSize(width: 180, height: 40))
    let window = attachPanel(host)
    defer { withExtendedLifetime(window) {} }
    host.layout()
    precondition(native.frame.size.width == 180 && native.frame.size.height == 18)
    host.frame = CGRect(origin: CGPoint(), size: CGSize(width: 110, height: 40))
    host.layout()
    precondition(native.frame.size.width == 110 && native.frame.size.height == 18)
    print("Flexible SwiftUI button resized its label without changing height")
}

@main struct CheckMenu {
    static func main() {
        initializeApp()
        precondition(checkStringFallback())
        checkStatusMenu()
        checkRenderHandler()
        checkButton()
        checkContextMenu()
        let main = applicationMenu()
        var calls = 0
        withCommandGraph {
            let graph = OAGSubgraphGetCurrent()!
            precondition(OAGSubgraphIsValid(graph))
            let cancelled = observe(graph) { calls += 100 }
            OAGSubgraphRemoveObserver(graph, cancelled)
            _ = observe(graph) {
                precondition(!OAGSubgraphIsValid(graph))
                calls += 1
                OAGSubgraphInvalidate(graph)
            }
        }
        precondition(calls == 1)
        var hits = 0
        withCommandGraph {
            let item = Button(action: { hits += 1 }) { Text(verbatim: "Run") }
            let more = Menu("More") {
                Button(action: { hits += 10 }) { Text(verbatim: "Other") }
            }
            let menu = CommandMenu(LocalizedStringKey(stringLiteral: "Actions")) {
                TupleView((item, Divider(), more))
            }
            let list = makeList(menu)
            var result = _ResolvedCommands(topLevelCommands: [], storage: [:], flags: [])
            list.resolveOperations(into: &result)
            menu._resolve(into: &result)
            precondition(result.topLevelCommands.count == 1 && result.storage.count == 1)
            precondition(commandCount(main) == 3 && commandIndex(main, preferenceString("Actions")) == 1)
            let actions = childMenu(main, 1)
            precondition(commandCount(actions) == 3 && commandIndex(actions, preferenceString("Run")) == 0)
            precondition(hits == 0)
            chooseCommand(actions, 0)
            precondition(hits == 1)
            chooseCommand(childMenu(actions, 2), 0)
            precondition(hits == 11)
        }
        precondition(commandCount(main) == 2)
        let popup = Menu("More") {
            Button(action: { hits += 1 }) { Text(verbatim: "Again") }
        }
        let host = NSHostingView(rootView: popup.buttonSizing(.flexible))
        host.frame = CGRect(origin: CGPoint(), size: CGSize(width: 150, height: 40))
        let window = attachPanel(host)
        defer { withExtendedLifetime(window) {} }
        host.layout()
        guard let button = findChild(host, NSPopUpButton.self) as? NSPopUpButton else {
            preconditionFailure("missing pop-up button")
        }
        precondition(button.frame.size.width == 150)
        let commands = button.menu()
        precondition(commandIndex(commands, preferenceString("More")) == 0)
        precondition(commandIndex(commands, preferenceString("Again")) == 1)
        chooseCommand(commands, 1)
        precondition(hits == 12)
        print("SwiftUI command graph, nesting, actions, removal and mounted menu passed")
    }
}

private func checkContextMenu() {
    var count = 0
    func target(_ name: String, delta: Int) -> some View {
        Text(verbatim: "Select").contextMenu {
            TupleView((Button(name) { count += delta }, Divider(),
                       Menu("More") { Button("Again") { count += 10 } }))
        }
    }
    let host = NSHostingView(rootView: target("Start", delta: 1))
    host.frame = CGRect(origin: CGPoint(), size: CGSize(width: 180, height: 80))
    let window = attachPanel(host)
    defer { withExtendedLifetime(window) {} }
    host.layout()
    let menu = localMenu(host)!
    precondition(commandCount(menu) == 3 && commandIndex(menu, preferenceString("Start")) == 0)
    chooseCommand(menu, 0)
    chooseCommand(childMenu(menu, 2), 0)
    precondition(count == 11)
    host.rootView = target("Change", delta: 3)
    host.layout()
    let updated = localMenu(host)!
    precondition(commandIndex(updated, preferenceString("Change")) == 0)
    chooseCommand(updated, 0)
    precondition(count == 14)
    let empty = NSHostingView(rootView: Color.red.contextMenu { EmptyView() })
    empty.frame = host.frame
    let other = attachPanel(empty)
    defer { withExtendedLifetime(other) {} }
    empty.layout()
    precondition(localMenu(empty) == nil)
    print("SwiftUI context menus handled nested actions, updated targets and empty content")
}
