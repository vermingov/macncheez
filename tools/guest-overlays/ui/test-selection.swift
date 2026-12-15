// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestPanels
import GuestDrawing
import GuestRendererTest
import GuestPreferences
import SwiftUI
import UIAdditions

private func mount<V: View>(_ root: V, check: (NSView) -> Void) {
    let host = NSHostingView(rootView: root)
    host.frame = CGRect(origin: CGPoint(), size: CGSize(width: 240, height: 120))
    let window = attachPanel(host)
    defer { withExtendedLifetime(window) {} }
    host.layout()
    check(host)
}

@main struct CheckSelection {
    static func main() {
        initializeApp()
        let value = "vælg 🪂\nCafé"
        let text = Text(verbatim: value)
        mount(text) { precondition(findChild($0, DarlingSelectableText.self) == nil) }
        mount(text.textSelection(.disabled).textSelection(.enabled)) {
            precondition(findChild($0, DarlingSelectableText.self) == nil)
        }
        let group = TupleView((text, Text(verbatim: "Other").textSelection(.disabled)))
        mount(group.textSelection(.enabled)) { host in
            let field = findChild(host, DarlingSelectableText.self) as! DarlingSelectableText
            precondition(field.isEditable() == 0 && field.isSelectable() != 0)
            precondition(field.frame.size.height > 15 && field.frame.size.width > 10)
            precondition(drawPixels(field) > 20)
            field.selectAll(nil)
            precondition(field.selectedRange().length == value.utf16.count)
            field.setSelectedRange(GuestTextRange(location: 5, length: 2))
            let content = field.string()
            precondition(withExtendedLifetime(content) { String(cString: preferenceUTF8(content)) } == value)
            field.display(NSAttributedString(string: preferenceString(value)))
            precondition(field.selectedRange().location == 5 && field.selectedRange().length == 2)
            field.display(NSAttributedString(string: preferenceString("ny")))
            precondition(field.selectedRange().location == 2 && field.selectedRange().length == 0)
        }
        print("SwiftUI text selection rendered read-only Unicode, respected inherited settings and preserved selection")
    }
}
