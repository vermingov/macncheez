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

import GuestPreferences

public struct TextField<Label: View>: View {
    private let title: String
    private let text: Binding<String>
    private let prompt: Text?
    public var body: some View { LineField(title: title, text: text, prompt: prompt) }
}
extension TextField where Label == Text {
    @_silgen_name("$s7SwiftUI9TextFieldVA2A0C0VRszrlE_4text6promptACyAEGqd___AA7BindingVySSGAESgtcSyRd__lufC")
    public init<S: StringProtocol>(_ title: S, text: Binding<String>, prompt: Text?) {
        self.title = String(title)
        self.text = text
        self.prompt = prompt
    }
}

private struct LineField: NSViewRepresentable {
    let title: String
    let text: Binding<String>
    let prompt: Text?
    func makeNSView(context: NSViewRepresentableContext<Self>) -> DarlingLineField {
        DarlingLineField(frame: CGRect())
    }
    func updateNSView(_ field: DarlingLineField, context: NSViewRepresentableContext<Self>) {
        let env = context.environment
        field.accessibilityLabel = preferenceString(title)
        field.setPlaceholderString(preferenceString(prompt?._resolveText(in: env) ?? title))
        field.setEnabled(env.isEnabled ? 1 : 0)
        Array(text.wrappedValue.utf16).withUnsafeBufferPointer { units in
            setLineField(field, units.baseAddress, units.count) { buffer, count in
                let value = String(decoding: UnsafeBufferPointer(start: buffer, count: count), as: UTF16.self)
                if text.wrappedValue != value { text.wrappedValue = value }
            }
        }
    }
    static func dismantleNSView(_ field: DarlingLineField, coordinator: ()) {
        field.publish = nil
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: DarlingLineField,
                      context: NSViewRepresentableContext<Self>) -> CGSize? {
        let size = nsView.intrinsicContentSize()
        return CGSize(width: proposal.width?.native ?? max(80, size.width), height: max(22, size.height))
    }
}
