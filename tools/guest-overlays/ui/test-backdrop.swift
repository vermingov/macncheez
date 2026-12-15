// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestPanels
import SwiftUI
import UIAdditions

private func check<V: View>(_ view: V, visible: Bool) {
    let host = NSHostingView(rootView: view)
    host.frame = CGRect(origin: CGPoint(), size: CGSize(width: 170, height: 110))
    let panel = attachPanel(host)
    defer { withExtendedLifetime(panel) {} }
    host.layout()
    let scroll = findChild(host, NSScrollView.self) as! NSScrollView
    precondition((scroll.drawsBackground() != 0) == visible)
    if let editor = scroll.documentView() as? NSTextView {
        precondition((editor.drawsBackground() != 0) == visible)
    }
}
@main struct CheckBackdrop {
    static func main() {
        initializeApp()
        let plain = ScrollView { Color.red }
        check(plain, visible: false)
        check(plain.scrollContentBackground(.visible), visible: true)
        let editor = TextEditor(text: Binding(get: { "body" }, set: { _ in }))
        check(editor, visible: true)
        check(editor.scrollContentBackground(.hidden), visible: false)
        let list = List<Int, _>(selection: nil) { Text(verbatim: "row") }
        check(list, visible: true)
        check(list.scrollContentBackground(.hidden), visible: false)
        let grouped = Form { Color.blue }.formStyle(GroupedFormStyle())
        check(grouped, visible: true)
        check(grouped.scrollContentBackground(.hidden), visible: false)
        print("SwiftUI applied automatic and explicit backgrounds in scroll views, lists, forms and text editors")
    }
}
