// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestPanels
import GuestPointerTest
import GuestMenuTest
import SwiftUI
import UIAdditions

private func descendants<V: NSView>(_ parent: NSView, _ type: V.Type) -> [V] {
    if let element = parent as? V { return [element] }
    return (0..<childCount(parent)).flatMap { descendants(childAt(parent, $0), type) }
}
@main struct CheckPicker {
    static func main() {
        initializeApp()
        var selected = 14
        var writes = 0
        let binding = Binding(get: { selected }, set: { selected = $0; writes += 1 })
        let options = ForEach(10..<13, id: \.self) { i in Text(verbatim: String(i)).tag(i + 4) }
        let choice = Picker("Choice", selection: binding) { options }.pickerStyle(RadioGroupPickerStyle())
        let host = NSHostingView(rootView: choice)
        host.frame = CGRect(origin: CGPoint(), size: CGSize(width: 250, height: 120))
        let window = attachPanel(host)
        defer { withExtendedLifetime(window) {} }
        host.layout()
        let buttons = descendants(host, DarlingRadio.self)
        precondition(buttons.map { $0.state() } == [1, 0, 0])
        buttons[2].performClick(nil)
        refreshApplication()
        precondition(selected == 16 && writes == 1)
        precondition(buttons.map { $0.state() } == [0, 0, 1])
        let picker = Picker(LocalizedStringKey(stringLiteral: "Options"), selection: binding) {
            options
        }.pickerStyle(SegmentedPickerStyle())
        let bar = NSHostingView(rootView: picker)
        bar.frame = host.frame
        let otherWindow = attachPanel(bar)
        defer { withExtendedLifetime(otherWindow) {} }
        bar.layout()
        let segments = descendants(bar, DarlingSelection.self)
        precondition(segments.map { $0.isAccessibilitySelected() } == [0, 0, 1])
        let frames = segments.map { bar.convert($0.bounds, from: $0) }
        precondition(frames[0].origin.x < frames[1].origin.x && frames[1].origin.x < frames[2].origin.x)
        let rect = frames[1]
        let point = CGPoint(x: rect.origin.x + rect.size.width / 2, y: rect.origin.y + rect.size.height / 2)
        precondition(tapHostedView(bar, point) > 0)
        refreshApplication()
        precondition(selected == 15 && writes == 2)
        precondition(segments.map { $0.isAccessibilitySelected() } == [0, 1, 0])
        precondition(buttons.map { $0.state() } == [0, 1, 0])
        var optional: Int? = 40
        let optionalBinding = Binding(get: { optional }, set: { optional = $0 })
        let mixed = Picker("Optional", selection: optionalBinding) {
            TupleView((Text(verbatim: "First").tag(40, includeOptional: true),
                       Text(verbatim: "Excluded").tag(41, includeOptional: false),
                       Text(verbatim: "Last").tag(42, includeOptional: true)))
        }.pickerStyle(RadioGroupPickerStyle())
        let optionalHost = NSHostingView(rootView: mixed)
        optionalHost.frame = host.frame
        let optionalWindow = attachPanel(optionalHost)
        defer { withExtendedLifetime(optionalWindow) {} }
        optionalHost.layout()
        let radios = descendants(optionalHost, DarlingRadio.self)
        precondition(radios.map { $0.state() } == [1, 0])
        radios[1].performClick(nil)
        refreshApplication()
        precondition(optional == 42 && radios.map { $0.state() } == [0, 1])
        print("SwiftUI optional picker tags included and excluded individual children")
        print("SwiftUI radio and segmented pickers shared a binding and selected tagged options")
    }
}
