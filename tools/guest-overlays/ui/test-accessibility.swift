// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import GuestAccessibility
import GuestPanels
import GuestPreferences
import SwiftUI
import UIAdditions

private func mount<V: View>(_ content: V, check: (DarlingAccessibilitySurface) -> Void) {
    let host = NSHostingView(rootView: content)
    host.frame = CGRect(origin: CGPoint(), size: CGSize(width: 140, height: 72))
    let window = attachPanel(host)
    defer { withExtendedLifetime(window) {} }
    host.layout()
    let node = findChild(host, DarlingAccessibilitySurface.self) as! DarlingAccessibilitySurface
    precondition(node.frame.size.width > 0 && node.frame.size.height > 0)
    precondition(node.hitTest(CGPoint(x: 1, y: 1)) == nil)
    check(node)
}

private func string(_ value: NSString?) -> String? {
    guard let value else { return nil }
    return withExtendedLifetime(value) { String(cString: preferenceUTF8(value)) }
}

@main struct CheckAccessibility {
    static func main() {
        initializeApp()
        let text: Text = Text(verbatim: "Visible").accessibilityLabel(LocalizedStringKey(stringLiteral: "Spoken"))
        let env = EnvironmentValues()
        precondition(text._resolveText(in: env) == "Visible")
        precondition(text.storedAccessibilityLabel?._resolveText(in: env) == "Spoken")
        var steps = 0
        let base = Color.red.accessibilityLabel("Zoom")
            .accessibilityValue(LocalizedStringKey(stringLiteral: "One"))
            .accessibilityHint(Text(verbatim: "Adjust level"))
            .accessibilityHint(Text(verbatim: "Inactive"), isEnabled: false)
            .accessibilityIdentifier("zoom-control")
            .accessibilityAddTraits(.isSelected)
            .accessibilityAdjustableAction { steps += $0 == .increment ? 1 : -1 }
        let hidden = base.accessibilityHidden(true).accessibilityAddTraits(.isHeader)
            .accessibilityValue("Two")
        mount(hidden) { node in
            precondition(node.accessibilityElement == 0 && node.accessibilitySelected == 1)
            precondition(string(node.accessibilityRole()) == "AXHeading")
            precondition(string(node.accessibilityValue) == "Two")
            precondition(node.accessibilityPerformIncrement() == 0 && steps == 0)
        }
        mount(base) { node in
            precondition(node.accessibilityElement == 1 && node.accessibilitySelected == 1)
            precondition(string(node.accessibilityRole()) == "AXSlider")
            precondition(string(node.accessibilityLabel) == "Zoom")
            precondition(string(node.accessibilityHelp) == "Adjust level")
            precondition(string(node.accessibilityValue) == "One")
            precondition(string(node.accessibilityIdentifier) == "zoom-control")
            precondition(node.accessibilityPerformIncrement() == 1 && steps == 1)
            precondition(node.accessibilityPerformDecrement() == 1 && steps == 0)
        }
        mount(base.environment(\.isEnabled, false)) { node in
            precondition(node.accessibilityPerformDecrement() == 0 && steps == 0)
        }
        print("SwiftUI accessible labels, hints, values, traits and guarded AppKit adjustments passed")
    }
}
