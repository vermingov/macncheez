// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import SwiftUI
import GuestPanels

public struct TextEditor: View {
    private let text: Binding<String>
    public init(text: Binding<String>) { self.text = text }
    public var body: some View { EditorBinding(text: text) }
}

package struct EditorBinding: NSViewRepresentable {
    let text: Binding<String>
    package init(text: Binding<String>) { self.text = text }
    package func makeNSView(context: NSViewRepresentableContext<Self>) -> DarlingEditor {
        let view = DarlingEditor(frame: CGRect())
        refresh(view)
        return view
    }
    package func updateNSView(_ view: DarlingEditor, context: NSViewRepresentableContext<Self>) {
        let draws = context.environment.drawsScrollBackground(default: true)
        view.setDrawsBackground(draws)
        (view.documentView() as? NSTextView)?.setDrawsBackground(draws)
        refresh(view)
    }
    package func refresh(_ view: DarlingEditor) {
        Array(text.wrappedValue.utf16).withUnsafeBufferPointer { utf16 in
            setEditor(view, utf16.baseAddress, utf16.count) { units, count in
                let value = String(decoding: UnsafeBufferPointer(start: units, count: count), as: UTF16.self)
                if text.wrappedValue != value { text.wrappedValue = value }
            }
        }
    }
    package func sizeThatFits(_ proposal: ProposedViewSize, nsView: DarlingEditor,
                              context: NSViewRepresentableContext<Self>) -> CGSize? {
        CGSize(width: proposal.width?.native ?? 100, height: proposal.height?.native ?? 100)
    }
}
