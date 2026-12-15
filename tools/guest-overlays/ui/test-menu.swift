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

@main struct CheckMenu {
    static func main() {
        initializeApp()
        precondition(checkStringFallback())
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
        let host = NSHostingView(rootView: popup)
        host.frame = CGRect(origin: CGPoint(), size: CGSize(width: 150, height: 40))
        let window = attachPanel(host)
        defer { withExtendedLifetime(window) {} }
        host.layout()
        guard let button = findChild(host, NSPopUpButton.self) as? NSPopUpButton else {
            preconditionFailure("missing pop-up button")
        }
        let commands = button.menu()
        precondition(commandIndex(commands, preferenceString("More")) == 0)
        precondition(commandIndex(commands, preferenceString("Again")) == 1)
        chooseCommand(commands, 1)
        precondition(hits == 12)
        print("SwiftUI command graph, nesting, actions, removal and mounted menu passed")
    }
}
