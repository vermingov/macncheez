// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import SwiftUI
import GuestPanels
import GuestPreferences
import UIAdditions

@main struct CheckEditor {
    static func main() {
        initializeApp()
        var model = "første\nlinje"
        var writes = 0
        let text = Binding(get: { model }, set: { model = $0; writes += 1 })
        let host = NSHostingView(rootView: TextEditor(text: text))
        host.frame = CGRect(origin: CGPoint(), size: CGSize(width: 260, height: 100))
        let window = attachPanel(host)
        defer { withExtendedLifetime(window) {} }
        host.layout()
        guard let editor = findChild(host, DarlingEditor.self) as? DarlingEditor,
              let area = editor.documentView() as? NSTextView else {
            preconditionFailure("missing multiline text view")
        }
        func contents() -> String {
            let value = area.string()
            return withExtendedLifetime(value) { String(cString: preferenceUTF8(value)) }
        }
        precondition(contents() == model && writes == 0)
        let sample = "ny linje\n🪂"
        area.setString(preferenceString(sample))
        area.didChangeText()
        precondition(model == sample && writes == 1)
        model = "external\nchange"
        EditorBinding(text: text).refresh(editor)
        precondition(contents() == model && writes == 1)
        area.setString(preferenceString(""))
        area.didChangeText()
        precondition(model.isEmpty && writes == 2)
        print("Mounted SwiftUI text editor synchronized multiline Unicode, replacement and deletion")
    }
}
