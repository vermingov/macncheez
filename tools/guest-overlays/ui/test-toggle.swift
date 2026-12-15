// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestPanels
import GuestPointerTest
import GuestMenuTest
import SwiftUI
import UIAdditions

private func mount<S: ToggleStyle>(_ style: S) {
    var value = false
    var writes = 0
    let binding = Binding(get: { value }, set: { value = $0; writes += 1 })
    let view = Toggle(isOn: binding) { Text(verbatim: "Show") }.toggleStyle(style)
    let host = NSHostingView(rootView: view)
    host.frame = CGRect(origin: CGPoint(), size: CGSize(width: 180, height: 80))
    let window = attachPanel(host)
    defer { withExtendedLifetime(window) {} }
    host.layout()
    if style is CheckboxToggleStyle {
        let checkbox = findChild(host, DarlingCheckbox.self) as! DarlingCheckbox
        precondition(checkbox.state() == 0)
        checkbox.performClick(nil)
        precondition(value && writes == 1 && checkbox.state() == 1)
        value = false
        refreshApplication()
        precondition(checkbox.state() == 0)
        precondition(tapHostedView(host, CGPoint(x: 104, y: 40)) > 0)
        precondition(value && writes == 2)
    } else {
        let selection = findChild(host, DarlingSelection.self) as! DarlingSelection
        precondition(tapHostedView(host, CGPoint(x: 90, y: 40)) > 0)
        refreshApplication()
        precondition(value && writes == 1 && selection.isAccessibilitySelected() != 0)
    }
}
@main struct CheckToggle {
    static func main() {
        initializeApp()
        mount(CheckboxToggleStyle())
        mount(ButtonToggleStyle())
        print("SwiftUI checkbox, clickable label, external state and button toggle passed")
    }
}
